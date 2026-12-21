using System.Text.Json;
using System.Text.Json.Serialization;

namespace Peek;

public enum Layout { Full, Line, Mini }
public enum Surface { Glass, Light, Dark, Clear }
public record Look(Layout Layout = Layout.Full, Surface Surface = Surface.Glass,
                   int Scale = 100, int Opacity = 100, bool White = false)
{
    public static readonly Look Discreet = new(Layout.Mini, Surface.Clear, 70, 45);
    [JsonIgnore] public bool Valid => Enum.IsDefined(Layout) && Enum.IsDefined(Surface) &&
        Scale is >= 55 and <= 150 && Opacity is >= 10 and <= 100;
}

public record Preferences
{
    public string? Current { get; init; }
    public string[] Recent { get; init; } = [];
    public Dictionary<string, string> Names { get; init; } = [];
    public Dictionary<string, Settings> Holdings { get; init; } = [];
    public Dictionary<string, Rule> Alerts { get; init; } = [];
    public string Latest { get; init; } = "";
    public bool AutoCheckUpdates { get; init; } = true;
    public DateTimeOffset LastUpdateCheck { get; init; }
    public string? SkippedVersion { get; init; }
    public byte[]? AvailableUpdate { get; init; }
    public bool Unread { get; init; }
    public bool Shortcut { get; init; } = true;
    public bool ShowProfit { get; init; } = true;
    public bool ShowMarketChange { get; init; }
    public bool ShowReturn { get; init; } = true;
    public Look Look { get; init; } = new();
    public Look? Previous { get; init; }

    public Preferences Select(Quote q)
    {
        string id = q.Security.Id;
        return this with {
            Recent = Recent.Prepend(Current).OfType<string>().Where(c => c != id).Distinct().Take(4).ToArray(),
            Current = id, Names = new(Names) { [id] = q.Name }
        };
    }

    public Preferences SetRule(string id, Rule rule)
    {
        var next = new Dictionary<string, Rule>(Alerts);
        if (rule.High == null && rule.Low == null) next.Remove(id);
        else next[id] = rule;
        return this with { Alerts = next };
    }

    public Preferences ChangeLook(Look look) => this with {
        Look = look, Previous = look.Layout == Layout.Mini ? Previous : null
    };
    public Preferences ToggleDiscreet() => this with {
        Look = Previous ?? Look.Discreet, Previous = Previous == null ? Look : null
    };

    public Preferences Merge(Dictionary<string, Settings> items)
    {
        var next = new Dictionary<string, Settings>(Holdings);
        foreach (var (id, settings) in items) next[id] = settings;
        return this with { Holdings = next };
    }
}

public record Backup(int Format, Dictionary<string, Settings> Holdings);
public sealed class Storage(string path)
{
    const int MaxBackup = 8 * 1024 * 1024;
    static readonly JsonSerializerOptions Json = new() {
        PropertyNamingPolicy = JsonNamingPolicy.CamelCase,
        DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull,
        AllowDuplicateProperties = false
    };
    public Preferences Load()
    {
        if (!File.Exists(path)) return new();
        var prefs = JsonSerializer.Deserialize<Preferences>(File.ReadAllBytes(path), Json);
        if (prefs == null || prefs.Look?.Valid != true || prefs.Previous?.Valid == false ||
            prefs.Recent == null || prefs.Holdings == null || prefs.Names == null || prefs.Alerts == null ||
            prefs.Current != null && Security.Parse(prefs.Current)?.Id != prefs.Current ||
            prefs.Recent.Any(id => id == null || Security.Parse(id)?.Id != id))
            throw new InvalidDataException("本地配置格式有误。");
        Validate(prefs.Holdings, Market.Now);
        return prefs;
    }

    static void Write(string file, byte[] bytes)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(Path.GetFullPath(file))!);
        string tmp = file + "." + Guid.NewGuid().ToString("N") + ".tmp";
        try
        {
            File.WriteAllBytes(tmp, bytes);
            File.Move(tmp, file, overwrite: true);
        }
        finally { if (File.Exists(tmp)) File.Delete(tmp); }
    }

    public void Save(Preferences prefs) => Write(path, JsonSerializer.SerializeToUtf8Bytes(prefs, Json));

    static void Validate(Dictionary<string, Settings> items, DateTime now)
    {
        foreach (var (id, settings) in items)
        {
            if (Security.Parse(id) is not Security s || s.Id != id || settings == null)
                throw new InvalidDataException("备份中有无效代码或空记录。");
            settings.Parse(s, now);
        }
    }

    public static Dictionary<string, Settings> ReadBackup(byte[] bytes, DateTime now)
    {
        if (bytes.Length > MaxBackup) throw new InvalidDataException("备份超过 8 MB。");
        using var doc = JsonDocument.Parse(bytes);
        if (!doc.RootElement.TryGetProperty("format", out var format) || format.GetInt32() != 1 ||
            !doc.RootElement.TryGetProperty("holdings", out var items) || items.ValueKind != JsonValueKind.Object)
            throw new InvalidDataException("无法识别备份格式。");
        foreach (var pair in items.EnumerateObject())
            foreach (var key in new[] { "entries", "minimum", "rate" })
                if (!pair.Value.TryGetProperty(key, out var value) || value.ValueKind != JsonValueKind.String)
                    throw new InvalidDataException("备份中的持仓字段不完整。");
        var backup = JsonSerializer.Deserialize<Backup>(bytes, Json);
        if (backup?.Holdings is not { Count: > 0 and <= 1000 }) throw new InvalidDataException("备份需包含 1–1000 个代码。");
        Validate(backup.Holdings, now);
        return backup.Holdings;
    }

    public Dictionary<string, Settings> Import(string file)
    {
        if (new FileInfo(file).Length > MaxBackup) throw new InvalidDataException("备份超过 8 MB。");
        return ReadBackup(File.ReadAllBytes(file), Market.Now);
    }

    public void Export(string file, Preferences prefs)
    {
        if (string.Equals(Path.GetFullPath(file), Path.GetFullPath(path), StringComparison.OrdinalIgnoreCase))
            throw new InvalidDataException("请选择本地配置以外的文件。");
        if (prefs.Holdings.Count == 0) throw new InvalidDataException("暂时没有可导出的持仓设置。");
        var bytes = JsonSerializer.SerializeToUtf8Bytes(new Backup(1, prefs.Holdings), Json);
        ReadBackup(bytes, Market.Now);
        Write(file, bytes);
    }
}
