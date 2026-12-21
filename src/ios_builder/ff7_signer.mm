// A minimal Mach-O code signer for one arm64 dylib, using only Security.framework and
// CommonCrypto: SHA-256 CodeDirectory + empty requirements + CMS (PKCS#7) signature made with
// the identity from a .p12. Apple's intermediate certificates are copied from another signature
// (the app's own, which SideStore made), since a .p12 usually holds only the leaf.
#import <Foundation/Foundation.h>
#import <Security/Security.h>
#include <CommonCrypto/CommonDigest.h>
#include <mach-o/loader.h>
#include <algorithm>
#include <string>
#include <vector>
#include "ff7_signer.h"

typedef std::vector<uint8_t> Bytes;

// ---------------------------------------------------------------- DER
static void derLen(Bytes &o, size_t n) {
  if (n < 0x80) { o.push_back((uint8_t)n); return; }
  uint8_t tmp[8]; int k = 0;
  while (n) { tmp[k++] = n & 0xff; n >>= 8; }
  o.push_back(0x80 | k);
  while (k) o.push_back(tmp[--k]);
}
static Bytes tlv(uint8_t tag, const Bytes &c) { Bytes o{tag}; derLen(o, c.size()); o.insert(o.end(), c.begin(), c.end()); return o; }
static Bytes cat(std::initializer_list<Bytes> l) { Bytes o; for (auto &b : l) o.insert(o.end(), b.begin(), b.end()); return o; }
static Bytes seq(std::initializer_list<Bytes> l) { return tlv(0x30, cat(l)); }
static Bytes setOf(std::initializer_list<Bytes> l) { return tlv(0x31, cat(l)); }
static Bytes oid(const char *dotted) {
  std::vector<unsigned long> v; const char *p = dotted;
  while (*p) { v.push_back(strtoul(p, (char **)&p, 10)); if (*p == '.') p++; }
  Bytes c{(uint8_t)(v[0] * 40 + v[1])};
  for (size_t i = 2; i < v.size(); i++) {
    unsigned long x = v[i]; uint8_t tmp[10]; int k = 0;
    tmp[k++] = x & 0x7f; x >>= 7;
    while (x) { tmp[k++] = 0x80 | (x & 0x7f); x >>= 7; }
    while (k) c.push_back(tmp[--k]);
  }
  return tlv(0x06, c);
}
static Bytes derNull() { return Bytes{0x05, 0x00}; }
static Bytes octets(const Bytes &b) { return tlv(0x04, b); }
static Bytes integer1() { return Bytes{0x02, 0x01, 0x01}; }

struct Node { uint8_t tag = 0; const uint8_t *start = nullptr, *body = nullptr; size_t len = 0, total = 0; };
static bool derRead(const uint8_t *p, const uint8_t *end, Node &n) {
  if (end - p < 2) return false;
  n.start = p; n.tag = p[0];
  size_t i = 1, len = p[1];
  if (len & 0x80) {
    int k = len & 0x7f; if (k == 0 || k > 4 || end - p < 2 + k) return false;
    len = 0; for (int j = 0; j < k; j++) len = (len << 8) | p[2 + j];
    i += 1 + k;
  } else i += 1;
  if ((size_t)(end - p) < i + len) return false;
  n.body = p + i; n.len = len; n.total = i + len;
  return true;
}
static std::vector<Node> children(const Node &n) {
  std::vector<Node> out; const uint8_t *p = n.body, *e = n.body + n.len;
  while (p < e) { Node c; if (!derRead(p, e, c)) break; out.push_back(c); p += c.total; }
  return out;
}
static Bytes raw(const Node &n) { return Bytes(n.start, n.start + n.total); }

// issuer and serial (whole TLVs) and the subject's OU (the team ID) of a certificate
static bool certInfo(const Bytes &cert, Bytes &issuer, Bytes &serial, std::string &ou, std::string &cn) {
  Node c; if (!derRead(cert.data(), cert.data() + cert.size(), c)) return false;
  auto cc = children(c); if (cc.empty()) return false;
  auto tbs = children(cc[0]); size_t i = 0;
  if (!tbs.empty() && tbs[0].tag == 0xA0) i = 1;
  if (tbs.size() < i + 5) return false;
  serial = raw(tbs[i]); issuer = raw(tbs[i + 2]);
  for (auto &rdn : children(tbs[i + 4]))
    for (auto &atv : children(rdn)) {
      auto kv = children(atv); if (kv.size() != 2) continue;
      Bytes o = raw(kv[0]);
      std::string val((const char *)kv[1].body, kv[1].len);
      if (o == oid("2.5.4.11")) ou = val;
      if (o == oid("2.5.4.3")) cn = val;
    }
  return true;
}

// ---------------------------------------------------------------- Mach-O
static void put32be(Bytes &b, uint32_t v) { for (int s = 24; s >= 0; s -= 8) b.push_back((v >> s) & 0xff); }
static void put64be(Bytes &b, uint64_t v) { for (int s = 56; s >= 0; s -= 8) b.push_back((v >> s) & 0xff); }
static uint32_t get32be(const uint8_t *p) { return (uint32_t)p[0] << 24 | p[1] << 16 | p[2] << 8 | p[3]; }
static Bytes sha256(const uint8_t *p, size_t n) { Bytes h(32); CC_SHA256(p, (CC_LONG)n, h.data()); return h; }

struct MachO { linkedit_data_command *sig = nullptr; segment_command_64 *linkedit = nullptr, *text = nullptr; };
static bool parseMachO(Bytes &f, MachO &m, std::string &err) {
  if (f.size() < sizeof(mach_header_64)) { err = "file too small"; return false; }
  auto *h = (mach_header_64 *)f.data();
  if (h->magic != MH_MAGIC_64) { err = "not a thin 64-bit Mach-O"; return false; }
  uint8_t *p = f.data() + sizeof(mach_header_64);
  for (uint32_t i = 0; i < h->ncmds; i++) {
    auto *lc = (load_command *)p;
    if (lc->cmd == LC_CODE_SIGNATURE) m.sig = (linkedit_data_command *)lc;
    if (lc->cmd == LC_SEGMENT_64) {
      auto *s = (segment_command_64 *)lc;
      if (!strncmp(s->segname, "__LINKEDIT", 16)) m.linkedit = s;
      if (!strncmp(s->segname, "__TEXT", 16)) m.text = s;
    }
    p += lc->cmdsize;
  }
  if (!m.sig) { err = "no LC_CODE_SIGNATURE (link with -adhoc_codesign)"; return false; }
  if (!m.linkedit || !m.text) { err = "no __LINKEDIT or __TEXT"; return false; }
  return true;
}

// A signed Mach-O's bytes (the arm64 slice of a fat one) and where its signature SuperBlob starts.
static bool readSuperBlob(const char *path, Bytes &f, size_t &start, std::string &err) {
  NSData *d = [NSData dataWithContentsOfFile:@(path)];
  if (!d) { err = "cannot read"; return false; }
  f.assign((const uint8_t *)d.bytes, (const uint8_t *)d.bytes + d.length);
  // fat: take the arm64 slice
  if (f.size() > 8 && get32be(f.data()) == 0xcafebabe) {
    uint32_t n = get32be(f.data() + 4); bool found = false;
    for (uint32_t i = 0; i < n; i++) {
      const uint8_t *a = f.data() + 8 + i * 20;
      if (get32be(a) == 0x0100000c) { uint32_t off = get32be(a + 8), sz = get32be(a + 12); f = Bytes(f.begin() + off, f.begin() + off + sz); found = true; break; }
    }
    if (!found) { err = "no arm64 slice"; return false; }
  }
  MachO m; if (!parseMachO(f, m, err)) return false;
  start = m.sig->dataoff;
  if (start + 12 > f.size() || get32be(f.data() + start) != 0xfade0cc0) { err = "no SuperBlob"; return false; }
  return true;
}

NSDictionary *signer_read_entitlements(const char *path) {
  Bytes f; size_t start = 0; std::string err;
  if (!readSuperBlob(path, f, start, err)) return nil;
  const uint8_t *sb = f.data() + start;
  const size_t room = f.size() - start;
  uint32_t count = get32be(sb + 8);
  for (uint32_t i = 0; i < count && 12 + (size_t)i * 8 + 8 <= room; i++) {
    if (get32be(sb + 12 + i * 8) != 5) continue;             // the entitlements slot
    size_t off = get32be(sb + 16 + i * 8);
    if (off + 8 > room || get32be(sb + off) != 0xfade7171) return nil;
    size_t len = get32be(sb + off + 4);
    if (len < 8 || off + len > room) return nil;
    id p = [NSPropertyListSerialization propertyListWithData:[NSData dataWithBytes:sb + off + 8 length:len - 8]
                                                     options:0 format:nil error:nil];
    return [p isKindOfClass:NSDictionary.class] ? p : nil;
  }
  return nil;
}

// The signature blob of a signed Mach-O: certificates of its CMS, team ID and identifier of its CD.
bool signer_read_signature(const char *path, std::vector<Bytes> &certs, std::string &team, std::string &ident, std::string &err) {
  Bytes f; size_t start = 0;
  if (!readSuperBlob(path, f, start, err)) return false;
  const uint8_t *sb = f.data() + start;
  uint32_t count = get32be(sb + 8);
  for (uint32_t i = 0; i < count; i++) {
    uint32_t type = get32be(sb + 12 + i * 8), off = get32be(sb + 16 + i * 8);
    const uint8_t *b = sb + off;
    if (type == 0 && get32be(b) == 0xfade0c02) {
      ident = (const char *)b + get32be(b + 20);
      if (get32be(b + 8) >= 0x20200 && get32be(b + 48)) team = (const char *)b + get32be(b + 48);
    }
    if (type == 0x10000 && get32be(b) == 0xfade0b01) {
      uint32_t len = get32be(b + 4);
      Node ci; if (!derRead(b + 8, b + len, ci)) continue;
      auto cic = children(ci); if (cic.size() < 2) continue;
      auto sd = children(cic[1]); if (sd.empty()) continue;
      for (auto &x : children(sd[0])) if (x.tag == 0xA0) for (auto &c : children(x)) certs.push_back(raw(c));
    }
  }
  return true;
}

bool signer_sign(const char *inPath, const char *outPath, const char *identifier, NSData *p12, NSString *password,
                 const std::vector<Bytes> &extraCerts, std::string &log, std::string &err) {
  // the identity
  CFArrayRef items = nullptr;
  OSStatus st = SecPKCS12Import((__bridge CFDataRef)p12, (__bridge CFDictionaryRef) @{(__bridge id)kSecImportExportPassphrase : password}, &items);
  if (st != errSecSuccess || !items || CFArrayGetCount(items) == 0) { err = "p12 import failed: OSStatus " + std::to_string(st); return false; }
  NSDictionary *item = (__bridge NSDictionary *)CFArrayGetValueAtIndex(items, 0);
  SecIdentityRef ident = (__bridge SecIdentityRef)item[(__bridge id)kSecImportItemIdentity];
  SecCertificateRef leafRef = nullptr; SecKeyRef key = nullptr;
  SecIdentityCopyCertificate(ident, &leafRef); SecIdentityCopyPrivateKey(ident, &key);
  if (!leafRef || !key) { err = "no certificate or key in the p12"; return false; }
  NSData *leafData = (__bridge_transfer NSData *)SecCertificateCopyData(leafRef);
  Bytes leaf((const uint8_t *)leafData.bytes, (const uint8_t *)leafData.bytes + leafData.length);
  Bytes issuer, serial; std::string team, cn;
  if (!certInfo(leaf, issuer, serial, team, cn)) { err = "cannot parse the certificate"; return false; }
  log += "certificate: " + cn + ", team " + team + "\n";
  std::vector<Bytes> certs{leaf};
  for (auto &c : extraCerts) if (c != leaf) certs.push_back(c);
  // the p12's own chain, if it has one
  NSArray *chain = item[(__bridge id)kSecImportItemCertChain];
  for (id c in chain) {
    NSData *cd = (__bridge_transfer NSData *)SecCertificateCopyData((__bridge SecCertificateRef)c);
    Bytes b((const uint8_t *)cd.bytes, (const uint8_t *)cd.bytes + cd.length);
    bool have = false; for (auto &x : certs) if (x == b) have = true;
    if (!have) certs.push_back(b);
  }
  log += "certificates in the signature: " + std::to_string(certs.size()) + "\n";
  Bytes certSet; for (auto &c : certs) certSet.insert(certSet.end(), c.begin(), c.end());

  // the file
  NSData *d = [NSData dataWithContentsOfFile:@(inPath)];
  if (!d) { err = "cannot read input"; return false; }
  Bytes f((const uint8_t *)d.bytes, (const uint8_t *)d.bytes + d.length);
  MachO m; if (!parseMachO(f, m, err)) return false;
  const uint32_t page = 4096, codeLimit = m.sig->dataoff;
  const uint32_t nCode = (codeLimit + page - 1) / page, nSpecial = 2;
  std::string idstr(identifier);
  uint32_t identOff = 88, teamOff = identOff + (uint32_t)idstr.size() + 1;
  uint32_t hashOff = teamOff + (uint32_t)team.size() + 1 + nSpecial * 32;
  uint32_t cdLen = hashOff + nCode * 32;
  size_t estimate = 12 + 3 * 8 + cdLen + 12 + 8 + certSet.size() + 1600;
  uint32_t sigSize = (uint32_t)((estimate + 15) & ~15ul);
  const uint64_t textOff = m.text->fileoff, textSize = m.text->filesize;
  // header first: the first page is hashed
  m.sig->datasize = sigSize;
  m.linkedit->filesize = codeLimit + sigSize - m.linkedit->fileoff;
  m.linkedit->vmsize = (m.linkedit->filesize + 0x3fff) & ~0x3fffull;
  f.resize(codeLimit); f.resize(codeLimit + sigSize, 0);

  Bytes reqs; put32be(reqs, 0xfade0c01); put32be(reqs, 12); put32be(reqs, 0);
  Bytes cd;
  put32be(cd, 0xfade0c02); put32be(cd, cdLen); put32be(cd, 0x20400); put32be(cd, 0);
  put32be(cd, hashOff); put32be(cd, identOff); put32be(cd, nSpecial); put32be(cd, nCode); put32be(cd, codeLimit);
  cd.push_back(32); cd.push_back(2); cd.push_back(0); cd.push_back(12);   // SHA-256, platform 0, 4 KB pages
  put32be(cd, 0); put32be(cd, 0); put32be(cd, teamOff); put32be(cd, 0); put64be(cd, 0);
  put64be(cd, textOff); put64be(cd, textSize); put64be(cd, 0);
  cd.insert(cd.end(), idstr.begin(), idstr.end()); cd.push_back(0);
  cd.insert(cd.end(), team.begin(), team.end()); cd.push_back(0);
  Bytes reqHash = sha256(reqs.data(), reqs.size());
  cd.insert(cd.end(), reqHash.begin(), reqHash.end());       // slot -2: requirements
  cd.insert(cd.end(), 32, 0);                                 // slot -1: Info.plist (none)
  for (uint32_t i = 0; i < nCode; i++) {
    uint32_t off = i * page, n = std::min(page, codeLimit - off);
    Bytes h = sha256(f.data() + off, n); cd.insert(cd.end(), h.begin(), h.end());
  }
  if (cd.size() != cdLen) { err = "CodeDirectory size mismatch"; return false; }
  Bytes cdHash = sha256(cd.data(), cd.size());

  // CMS
  Bytes sha256Alg = seq({oid("2.16.840.1.101.3.4.2.1"), derNull()});
  NSDictionary *pl = @{@"cdhashes" : @[ [NSData dataWithBytes:cdHash.data() length:20] ]};
  NSData *plData = [NSPropertyListSerialization dataWithPropertyList:pl format:NSPropertyListXMLFormat_v1_0 options:0 error:nil];
  Bytes plist((const uint8_t *)plData.bytes, (const uint8_t *)plData.bytes + plData.length);
  NSDateFormatter *fmt = [NSDateFormatter new];
  fmt.timeZone = [NSTimeZone timeZoneWithAbbreviation:@"UTC"]; fmt.dateFormat = @"yyMMddHHmmss'Z'";
  fmt.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
  std::string t = [fmt stringFromDate:[NSDate date]].UTF8String;
  std::vector<Bytes> attrs{
    seq({oid("1.2.840.113549.1.9.3"), setOf({oid("1.2.840.113549.1.7.1")})}),
    seq({oid("1.2.840.113549.1.9.5"), setOf({tlv(0x17, Bytes(t.begin(), t.end()))})}),
    seq({oid("1.2.840.113549.1.9.4"), setOf({octets(cdHash)})}),
    seq({oid("1.2.840.113635.100.9.1"), setOf({octets(plist)})}),
    seq({oid("1.2.840.113635.100.9.2"), setOf({seq({oid("2.16.840.1.101.3.4.2.1"), octets(cdHash)})})}),
  };
  std::sort(attrs.begin(), attrs.end());                     // DER: a SET OF is sorted
  Bytes attrBody; for (auto &a : attrs) attrBody.insert(attrBody.end(), a.begin(), a.end());
  Bytes toSign = tlv(0x31, attrBody);
  CFErrorRef cfe = nullptr;
  NSData *sig = (__bridge_transfer NSData *)SecKeyCreateSignature(key, kSecKeyAlgorithmRSASignatureMessagePKCS1v15SHA256,
                                                                   (__bridge CFDataRef)[NSData dataWithBytes:toSign.data() length:toSign.size()], &cfe);
  if (!sig) { err = "signing failed: " + std::string(cfe ? [(__bridge NSError *)cfe description].UTF8String : "?"); return false; }
  Bytes sigB((const uint8_t *)sig.bytes, (const uint8_t *)sig.bytes + sig.length);
  Bytes signerInfo = seq({integer1(), seq({issuer, serial}), sha256Alg, tlv(0xA0, attrBody),
                          seq({oid("1.2.840.113549.1.1.1"), derNull()}), octets(sigB)});
  Bytes signedData = seq({integer1(), setOf({sha256Alg}), seq({oid("1.2.840.113549.1.7.1")}), tlv(0xA0, certSet),
                          setOf({signerInfo})});
  Bytes cms = seq({oid("1.2.840.113549.1.7.2"), tlv(0xA0, signedData)});
  Bytes wrap; put32be(wrap, 0xfade0b01); put32be(wrap, 8 + (uint32_t)cms.size()); wrap.insert(wrap.end(), cms.begin(), cms.end());

  // SuperBlob: CD, requirements, signature
  uint32_t o0 = 12 + 3 * 8, o1 = o0 + cdLen, o2 = o1 + (uint32_t)reqs.size(), total = o2 + (uint32_t)wrap.size();
  if (total > sigSize) { err = "signature larger than reserved"; return false; }
  Bytes sb; put32be(sb, 0xfade0cc0); put32be(sb, total); put32be(sb, 3);
  put32be(sb, 0); put32be(sb, o0); put32be(sb, 2); put32be(sb, o1); put32be(sb, 0x10000); put32be(sb, o2);
  sb.insert(sb.end(), cd.begin(), cd.end()); sb.insert(sb.end(), reqs.begin(), reqs.end()); sb.insert(sb.end(), wrap.begin(), wrap.end());
  std::copy(sb.begin(), sb.end(), f.begin() + codeLimit);
  if (![[NSData dataWithBytes:f.data() length:f.size()] writeToFile:@(outPath) atomically:YES]) { err = "cannot write output"; return false; }
  char hex[41]; for (int i = 0; i < 20; i++) snprintf(hex + 2 * i, 3, "%02x", cdHash[i]);
  log += std::string("signed, CDHash ") + hex + ", " + std::to_string(nCode) + " pages\n";
  CFRelease(items);
  return true;
}
