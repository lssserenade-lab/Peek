using System.IO.Compression;
using System.Security.Cryptography;
using System.Text.Json;

namespace Peek;

public sealed record PeekUpdate(string Product, string Version, string Notes, string Mac, string Windows, string Exe)
{
    public const string Releases = "https://github.com/lssserenade-lab/Peek/releases";
    public const string Latest = "https://api.github.com/repos/lssserenade-lab/Peek/releases/latest";
    static readonly HttpClient Client = new(new HttpClientHandler { UseCookies = false }) {
        Timeout = TimeSpan.FromMinutes(8)
    };
    static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web) { AllowDuplicateProperties = false };
    record Envelope(byte[] Payload, byte[] Signature);

    static InvalidDataException Invalid() => new("更新验证失败，已停止。请从发布页核对版本。");

    public static System.Version ParseVersion(string value)
    {
        if (value == null || value.Length > 17 || value.Split('.').Any(x => x.Length > 5) ||
            !System.Version.TryParse(value, out var parsed) || parsed.Build < 0 ||
            parsed.Revision >= 0 || parsed.ToString() != value) throw Invalid();
        return parsed;
    }

    public static string? Newer(byte[] data, string current)
    {
        using var doc = JsonDocument.Parse(data);
        var release = doc.RootElement;
        string? tag = release.GetProperty("tag_name").GetString();
        if (release.GetProperty("draft").GetBoolean() || release.GetProperty("prerelease").GetBoolean() ||
            tag == null || !tag.StartsWith('v')) return null;
        return ParseVersion(tag[1..]) > ParseVersion(current) ? tag[1..] : null;
    }

    public static PeekUpdate Verify(byte[] data, string current, string? expected = null)
    {
        using var reader = new StreamReader(typeof(PeekUpdate).Assembly.GetManifestResourceStream("Peek.UpdatePublicKey")!);
        return VerifySignature(data, current, expected, Convert.FromBase64String(reader.ReadToEnd()));
    }

    internal static PeekUpdate VerifySignature(byte[] data, string current, string? expected, byte[] key)
    {
        if (data.Length > 8192) throw Invalid();
        var box = JsonSerializer.Deserialize<Envelope>(data, Json) ?? throw Invalid();
        using var signer = ECDsa.Create();
        signer.ImportSubjectPublicKeyInfo(key, out int size);
        if (size != key.Length || box.Payload == null || box.Signature == null ||
            !signer.VerifyData(box.Payload, box.Signature, HashAlgorithmName.SHA256, DSASignatureFormat.Rfc3279DerSequence))
            throw Invalid();
        var update = JsonSerializer.Deserialize<PeekUpdate>(box.Payload, Json) ?? throw Invalid();
        if (update.Product != "Peek-1" || (expected != null && update.Version != expected) ||
            ParseVersion(update.Version) <= ParseVersion(current) || update.Notes == null ||
            System.Text.Encoding.UTF8.GetByteCount(update.Notes) > 600 ||
            update.Windows?.Length != 64 || update.Exe?.Length != 64 ||
            !update.Windows.All(Uri.IsHexDigit) || !update.Exe.All(Uri.IsHexDigit)) throw Invalid();
        return update;
    }

    static async Task<byte[]> Fetch(string url, int limit, CancellationToken token, IProgress<int>? progress = null)
    {
        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(token);
        timeout.CancelAfter(TimeSpan.FromSeconds(limit <= 262144 ? 15 : 480));
        using var request = new HttpRequestMessage(HttpMethod.Get, url);
        request.Headers.UserAgent.ParseAdd("Peek-Desktop");
        using var response = await Client.SendAsync(request, HttpCompletionOption.ResponseHeadersRead, timeout.Token).ConfigureAwait(false);
        var size = response.Content.Headers.ContentLength;
        if (response.StatusCode != System.Net.HttpStatusCode.OK || size > limit ||
            response.RequestMessage?.RequestUri?.Scheme != "https") throw new HttpRequestException();
        using var stream = await response.Content.ReadAsStreamAsync(timeout.Token).ConfigureAwait(false);
        using var output = new MemoryStream((int)(size ?? 0));
        byte[] buffer = new byte[65536];
        int last = 0;
        int count;
        while ((count = await stream.ReadAsync(buffer, timeout.Token).ConfigureAwait(false)) > 0)
        {
            if (output.Length + count > limit) throw Invalid();
            output.Write(buffer,0,count);
            if (size > 0 && output.Length * 100 / size.Value > last)
                progress?.Report(last = (int)(output.Length * 100 / size.Value));
        }
        return output.ToArray();
    }

    public static async Task<byte[]?> Check(string current, CancellationToken token)
    {
        string? version = Newer(await Fetch(Latest, 262144, token), current);
        if (version == null) return null;
        var data = await Fetch($"{Releases}/download/v{version}/Peek-Update.json", 8192, token);
        Verify(data, current, version);
        return data;
    }

    public async Task Download(string path, IProgress<int> progress, CancellationToken token)
    {
        var zip = await Fetch($"{Releases}/download/v{Version}/Peek-{Version}-Windows-x64.zip",
            160 * 1024 * 1024, token, progress).ConfigureAwait(false);
        Extract(zip, path);
    }

    public void CheckExe(string path)
    {
        using var stream = File.OpenRead(path);
        if (Convert.ToHexStringLower(SHA256.HashData(stream)) != Exe) throw Invalid();
    }

    public void Extract(byte[] data, string path)
    {
        if (Convert.ToHexStringLower(SHA256.HashData(data)) != Windows) throw Invalid();
        using var zip = new ZipArchive(new MemoryStream(data), ZipArchiveMode.Read);
        var exe = zip.GetEntry("Peek.exe");
        if (exe == null || exe.Length is <= 0 or > 256 * 1024 * 1024) throw Invalid();
        exe.ExtractToFile(path, overwrite: false);
        CheckExe(path);
    }
}
