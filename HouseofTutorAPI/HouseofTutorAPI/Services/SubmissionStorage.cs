namespace HouseofTutorAPI.Services;

/// <summary>Assignment files live outside wwwroot, so they are only reachable through an authorized API.</summary>
public sealed class SubmissionStorage
{
    public const int MaxFiles = 5;
    public const long MaxBytes = 10 * 1024 * 1024;

    private static readonly Dictionary<string, string> Types = new(StringComparer.OrdinalIgnoreCase)
    {
        [".pdf"] = "application/pdf",
        [".doc"] = "application/msword",
        [".docx"] = "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
        [".ppt"] = "application/vnd.ms-powerpoint",
        [".pptx"] = "application/vnd.openxmlformats-officedocument.presentationml.presentation",
        [".xls"] = "application/vnd.ms-excel",
        [".xlsx"] = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        [".txt"] = "text/plain",
        [".zip"] = "application/zip",
        [".jpg"] = "image/jpeg",
        [".jpeg"] = "image/jpeg",
        [".png"] = "image/png"
    };

    private readonly string root;
    public SubmissionStorage(IWebHostEnvironment env) =>
        root = Path.Combine(env.ContentRootPath, "PrivateUploads", "Submissions");

    public static string? Validate(IReadOnlyCollection<IFormFile> files)
    {
        if (files.Count == 0) return "Choose at least one file.";
        if (files.Count > MaxFiles) return $"Upload at most {MaxFiles} files.";
        foreach (var file in files)
        {
            var name = Path.GetFileName(file.FileName);
            if (file.Length == 0) return $"{name} is empty.";
            if (file.Length > MaxBytes) return $"{name} is larger than 10 MB.";
            if (!Types.ContainsKey(Path.GetExtension(name)))
                return $"{name}: allowed types are {string.Join(", ", Types.Keys)}.";
        }
        return null;
    }

    /// <summary>The stored name is random; the user's file name is only kept as a label.</summary>
    public async Task<(string Stored, string Original, string ContentType)> Save(IFormFile file)
    {
        Directory.CreateDirectory(root);
        var original = Path.GetFileName(file.FileName);
        if (original.Length > 200) original = original[^200..];
        var extension = Path.GetExtension(original).ToLowerInvariant();
        var stored = Guid.NewGuid().ToString("N") + extension;
        await using var target = File.Create(Path.Combine(root, stored));
        await file.CopyToAsync(target);
        return (stored, original, Types[extension]);
    }

    public string? Find(string storedName)
    {
        var path = Path.Combine(root, Path.GetFileName(storedName));
        return File.Exists(path) ? path : null;
    }

    public void Delete(string storedName)
    {
        var path = Find(storedName);
        if (path != null) File.Delete(path);
    }
}
