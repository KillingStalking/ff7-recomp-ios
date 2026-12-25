using System.Diagnostics;
using System.IO.Compression;
using System.Text.Json;

namespace FF7RecompBuilder;

/// The Builder keeps itself up to date from this fork's GitHub releases. At start it asks for the
/// latest release, and when it is newer than this one "Update and restart" downloads its Windows
/// zip, unpacks it, and hands over to a small script that waits for this window to close, puts the
/// new files in place (the builder folder replaced whole, the exe and README beside it) and opens
/// the new Builder. The player's game folder setting, Steam sign-in and work folder live in
/// %LOCALAPPDATA%\\FF7Recomp Builder, so they stay.
static class SelfUpdate
{
    const string Repository = "KillingStalking/ff7-recomp-ios";
    const string Latest = "https://api.github.com/repos/" + Repository + "/releases/latest";
    public const string ReleasesPage = "https://github.com/" + Repository + "/releases/latest";
    const string ExeName = "FF7Recomp Builder.exe";

    public sealed record Release(string Version, string Page, string Zip, long Size);

    static readonly HttpClient http = MakeClient();

    static HttpClient MakeClient()
    {
        var c = new HttpClient { Timeout = TimeSpan.FromMinutes(30) };
        c.DefaultRequestHeaders.UserAgent.ParseAdd("FF7Recomp-Builder");
        return c;
    }

    /// This Builder's release (builder\\VERSION, written by tools/package_builder_windows.py).
    public static string Current
    {
        get
        {
            try { return File.ReadAllText(Path.Combine(Parts.Dir, "VERSION")).Trim(); }
            catch { return "0"; }
        }
    }

    static string Folder => AppContext.BaseDirectory.TrimEnd(Path.DirectorySeparatorChar);
    static string Work => Path.Combine(Path.GetTempPath(), "FF7Recomp Builder update");

    /// The newer release with a Windows zip, or null (also when GitHub can't be reached).
    public static async Task<Release?> CheckAsync()
    {
        try { if (Directory.Exists(Work)) Directory.Delete(Work, true); } catch { }
        try
        {
            using var req = new HttpRequestMessage(HttpMethod.Get, Latest);
            req.Headers.Accept.ParseAdd("application/vnd.github+json");
            using var cts = new CancellationTokenSource(TimeSpan.FromSeconds(15));
            using var res = await http.SendAsync(req, cts.Token);
            if (!res.IsSuccessStatusCode) return null;
            using var doc = JsonDocument.Parse(await res.Content.ReadAsStringAsync(cts.Token));
            var root = doc.RootElement;
            var tag = root.GetProperty("tag_name").GetString() ?? "";
            if (!Newer(tag, Current)) return null;
            foreach (var a in root.GetProperty("assets").EnumerateArray())
            {
                var name = a.GetProperty("name").GetString() ?? "";
                if (name.StartsWith("FF7Recomp-Builder-Windows-") && name.EndsWith(".zip"))
                    return new Release(tag.TrimStart('v'),
                        root.TryGetProperty("html_url", out var h) ? h.GetString() ?? ReleasesPage : ReleasesPage,
                        a.GetProperty("browser_download_url").GetString() ?? "",
                        a.GetProperty("size").GetInt64());
            }
        }
        catch { }
        return null;
    }

    /// Whether the Builder's folder can be written (not under Program Files without admin).
    public static bool CanWrite()
    {
        try
        {
            var probe = Path.Combine(Folder, ".update-probe");
            File.WriteAllText(probe, "");
            File.Delete(probe);
            return true;
        }
        catch { return false; }
    }

    /// Downloads and unpacks the release, then starts the script that swaps the files once this
    /// process has exited. The caller closes the window after this returns.
    public static async Task PrepareAsync(Release r, IProgress<double> progress, CancellationToken ct)
    {
        Directory.CreateDirectory(Work);
        var zip = Path.Combine(Work, "update.zip");
        using (var res = await http.GetAsync(r.Zip, HttpCompletionOption.ResponseHeadersRead, ct))
        {
            res.EnsureSuccessStatusCode();
            var total = res.Content.Headers.ContentLength ?? r.Size;
            await using var src = await res.Content.ReadAsStreamAsync(ct);
            await using var dst = File.Create(zip);
            var buffer = new byte[1 << 20];
            long done = 0;
            int n;
            while ((n = await src.ReadAsync(buffer, ct)) > 0)
            {
                await dst.WriteAsync(buffer.AsMemory(0, n), ct);
                done += n;
                if (total > 0) progress.Report((double)done / total);
            }
        }
        var unpacked = Path.Combine(Work, "new");
        await Task.Run(() => ZipFile.ExtractToDirectory(zip, unpacked, true), ct);
        File.Delete(zip);
        // the zip holds one folder, "FF7Recomp Builder"
        var fresh = Directory.GetFiles(unpacked, ExeName, SearchOption.AllDirectories).FirstOrDefault()
            ?? throw new InvalidOperationException("the download holds no Builder");
        var freshDir = Path.GetDirectoryName(fresh)!;
        if (!Directory.Exists(Path.Combine(freshDir, "builder")))
            throw new InvalidOperationException("the download holds no builder folder");

        var script = Path.Combine(Work, "update.cmd");
        var pid = Environment.ProcessId;
        File.WriteAllText(script, string.Join("\r\n", new[]
        {
            "@echo off",
            ":wait",
            $"tasklist /FI \"PID eq {pid}\" 2>nul | find \"{pid}\" >nul && (timeout /t 1 /nobreak >nul & goto wait)",
            $"robocopy \"{freshDir}\\builder\" \"{Folder}\\builder\" /MIR /R:10 /W:1 /NFL /NDL /NJH /NJS /NP >nul",
            $"robocopy \"{freshDir}\" \"{Folder}\" /XD builder /R:10 /W:1 /NFL /NDL /NJH /NJS /NP >nul",
            $"start \"\" \"{Folder}\\{ExeName}\"",
            "",
        }));
        Process.Start(new ProcessStartInfo("cmd.exe", $"/c \"{script}\"")
        {
            CreateNoWindow = true,
            UseShellExecute = false,
            WorkingDirectory = Path.GetTempPath(),
        });
    }

    /// `a` is a later release than `b` ("v0.12" > "0.11.1", "0.7a" > "0.7").
    public static bool Newer(string a, string b)
    {
        static (int[] n, string l) Parts(string s)
        {
            s = s.Trim().TrimStart('v', 'V');
            var i = 0;
            while (i < s.Length && (char.IsDigit(s[i]) || s[i] == '.')) i++;
            var n = s[..i].Split('.', StringSplitOptions.RemoveEmptyEntries).Select(p => int.TryParse(p, out var v) ? v : 0).ToArray();
            return (n, s[i..].ToLowerInvariant());
        }
        var (na, la) = Parts(a);
        var (nb, lb) = Parts(b);
        for (int i = 0; i < Math.Max(na.Length, nb.Length); i++)
        {
            int x = i < na.Length ? na[i] : 0, y = i < nb.Length ? nb[i] : 0;
            if (x != y) return x > y;
        }
        return string.CompareOrdinal(la, lb) > 0;
    }

    public static void OpenPage(string page) =>
        Process.Start(new ProcessStartInfo(page) { UseShellExecute = true });
}
