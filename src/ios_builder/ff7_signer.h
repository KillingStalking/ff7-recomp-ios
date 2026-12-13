// The on-device Builder's code signer (ff7_signer.mm): signs the game's library with the
// player's own certificate (the .p12 SideStore uses), so iOS lets the app load it.
#pragma once
#import <Foundation/Foundation.h>
#include <string>
#include <vector>
bool signer_read_signature(const char *path, std::vector<std::vector<uint8_t>> &certs, std::string &team, std::string &ident, std::string &err);
bool signer_sign(const char *inPath, const char *outPath, const char *identifier, NSData *p12, NSString *password,
                 const std::vector<std::vector<uint8_t>> &extraCerts, std::string &log, std::string &err);
