using System.Globalization;
using System.IO.Compression;
using System.Security;
using System.Text;

namespace HouseofTutorAPI.Services;

public sealed record ReportTable(string Name, string[] Headers, List<object?[]> Rows);

public sealed record FinancialReport(string Title, List<(string Label, object? Value)> Summary, List<ReportTable> Tables);

/// <summary>Small dependency-free XLSX and PDF writers for the financial reports.</summary>
public static class ReportExporter
{
    public const string XlsxType = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet";
    public const string PdfType = "application/pdf";

    // ---------------------------------------------------------------- XLSX

    public static byte[] Xlsx(FinancialReport report)
    {
        var sheets = new List<(string Name, List<object?[]> Rows, int Columns)>
        {
            ("Summary", new List<object?[]> { new object?[] { report.Title } }
                .Concat(report.Summary.Select(s => new[] { (object?)s.Label, s.Value })).ToList(), 2)
        };
        sheets.AddRange(report.Tables.Select(t =>
            (t.Name, new List<object?[]> { t.Headers.Cast<object?>().ToArray() }.Concat(t.Rows).ToList(), t.Headers.Length)));

        using var stream = new MemoryStream();
        using (var zip = new ZipArchive(stream, ZipArchiveMode.Create, true))
        {
            void Add(string path, string xml)
            {
                using var writer = new StreamWriter(zip.CreateEntry(path).Open(), new UTF8Encoding(false));
                writer.Write("<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>" + xml);
            }

            const string ns = "http://schemas.openxmlformats.org";
            var numbers = Enumerable.Range(1, sheets.Count).ToList();
            Add("[Content_Types].xml",
                $"<Types xmlns=\"{ns}/package/2006/content-types\">" +
                "<Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/>" +
                "<Default Extension=\"xml\" ContentType=\"application/xml\"/>" +
                "<Override PartName=\"/xl/workbook.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml\"/>" +
                "<Override PartName=\"/xl/styles.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml\"/>" +
                string.Concat(numbers.Select(i => $"<Override PartName=\"/xl/worksheets/sheet{i}.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>")) +
                "</Types>");
            Add("_rels/.rels",
                $"<Relationships xmlns=\"{ns}/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"{ns}/officeDocument/2006/relationships/officeDocument\" Target=\"xl/workbook.xml\"/></Relationships>");
            Add("xl/workbook.xml",
                $"<workbook xmlns=\"{ns}/spreadsheetml/2006/main\" xmlns:r=\"{ns}/officeDocument/2006/relationships\"><sheets>" +
                string.Concat(numbers.Select(i => $"<sheet name=\"{Xml(sheets[i - 1].Name)}\" sheetId=\"{i}\" r:id=\"rId{i}\"/>")) +
                "</sheets></workbook>");
            Add("xl/_rels/workbook.xml.rels",
                $"<Relationships xmlns=\"{ns}/package/2006/relationships\">" +
                string.Concat(numbers.Select(i => $"<Relationship Id=\"rId{i}\" Type=\"{ns}/officeDocument/2006/relationships/worksheet\" Target=\"worksheets/sheet{i}.xml\"/>")) +
                $"<Relationship Id=\"rId{sheets.Count + 1}\" Type=\"{ns}/officeDocument/2006/relationships/styles\" Target=\"styles.xml\"/></Relationships>");
            // Style 1 = bold header, style 2 = money (#,##0.00).
            Add("xl/styles.xml",
                $"<styleSheet xmlns=\"{ns}/spreadsheetml/2006/main\">" +
                "<fonts count=\"2\"><font><sz val=\"11\"/><name val=\"Calibri\"/></font><font><b/><sz val=\"11\"/><name val=\"Calibri\"/></font></fonts>" +
                "<fills count=\"2\"><fill><patternFill patternType=\"none\"/></fill><fill><patternFill patternType=\"gray125\"/></fill></fills>" +
                "<borders count=\"1\"><border/></borders><cellStyleXfs count=\"1\"><xf/></cellStyleXfs>" +
                "<cellXfs count=\"3\"><xf/><xf fontId=\"1\" applyFont=\"1\"/><xf numFmtId=\"4\" applyNumberFormat=\"1\"/></cellXfs>" +
                "<cellStyles count=\"1\"><cellStyle name=\"Normal\" xfId=\"0\" builtinId=\"0\"/></cellStyles></styleSheet>");

            foreach (var i in numbers)
            {
                var sheet = sheets[i - 1];
                var xml = new StringBuilder($"<worksheet xmlns=\"{ns}/spreadsheetml/2006/main\"><cols><col min=\"1\" max=\"{Math.Max(sheet.Columns, 1)}\" width=\"22\" customWidth=\"1\"/></cols><sheetData>");
                for (var r = 0; r < sheet.Rows.Count; r++)
                {
                    xml.Append("<row>");
                    foreach (var value in sheet.Rows[r])
                    {
                        if (value is decimal money) xml.Append($"<c s=\"2\"><v>{money.ToString(CultureInfo.InvariantCulture)}</v></c>");
                        else if (value is int number) xml.Append($"<c><v>{number}</v></c>");
                        else xml.Append($"<c t=\"inlineStr\"{(r == 0 ? " s=\"1\"" : "")}><is><t>{Xml(Text(value))}</t></is></c>");
                    }
                    xml.Append("</row>");
                }
                Add($"xl/worksheets/sheet{i}.xml", xml.Append("</sheetData></worksheet>").ToString());
            }
        }
        return stream.ToArray();
    }

    // ----------------------------------------------------------------- PDF

    /// <summary>A4 landscape, monospaced so columns line up. Characters outside Latin-1 print as '?'.</summary>
    public static byte[] Pdf(FinancialReport report)
    {
        const int width = 140, perPage = 56;
        var lines = new List<string> { report.Title, "" };
        lines.AddRange(report.Summary.Select(s => $"{s.Label + ":",-32}{Text(s.Value)}"));

        foreach (var table in report.Tables)
        {
            lines.Add("");
            lines.Add(table.Name.ToUpperInvariant());
            if (table.Rows.Count == 0) { lines.Add("No records for this period."); continue; }
            var cells = table.Rows.Select(r => r.Select(Text).ToArray()).ToList();
            var widths = table.Headers.Select((h, i) => Math.Min(24, Math.Max(h.Length, cells.Max(c => c[i].Length)))).ToArray();
            // Shrink the widest columns until the row fits the page.
            while (widths.Sum() + widths.Length > width) widths[Array.IndexOf(widths, widths.Max())]--;
            string Row(string[] values) => string.Join(" ", values.Select((v, i) =>
                (v.Length > widths[i] ? v[..widths[i]] : v).PadRight(widths[i])));
            lines.Add(Row(table.Headers));
            lines.Add(new string('-', widths.Sum() + widths.Length - 1));
            lines.AddRange(cells.Select(Row));
        }

        var pages = lines.Chunk(perPage).ToList();
        var objects = new List<string>
        {
            "<< /Type /Catalog /Pages 2 0 R >>",
            $"<< /Type /Pages /Count {pages.Count} /Kids [{string.Join(" ", pages.Select((_, i) => $"{4 + i * 2} 0 R"))}] >>",
            "<< /Type /Font /Subtype /Type1 /BaseFont /Courier /Encoding /WinAnsiEncoding >>"
        };
        for (var i = 0; i < pages.Count; i++)
        {
            var content = new StringBuilder("BT /F1 9 Tf 9.5 TL 40 560 Td\n");
            foreach (var line in pages[i]) content.Append('(').Append(PdfText(line)).Append(") Tj T*\n");
            content.Append($"ET\nBT /F1 8 Tf 40 20 Td (Page {i + 1} of {pages.Count}) Tj ET");
            objects.Add($"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 842 595] /Resources << /Font << /F1 3 0 R >> >> /Contents {5 + i * 2} 0 R >>");
            objects.Add($"<< /Length {content.Length} >>\nstream\n{content}\nendstream");
        }

        var pdf = new StringBuilder("%PDF-1.4\n");
        var offsets = new List<int>();
        for (var i = 0; i < objects.Count; i++)
        {
            offsets.Add(pdf.Length);
            pdf.Append($"{i + 1} 0 obj\n{objects[i]}\nendobj\n");
        }
        var xref = pdf.Length;
        pdf.Append($"xref\n0 {objects.Count + 1}\n0000000000 65535 f \n");
        foreach (var offset in offsets) pdf.Append($"{offset:D10} 00000 n \n");
        pdf.Append($"trailer\n<< /Size {objects.Count + 1} /Root 1 0 R >>\nstartxref\n{xref}\n%%EOF");
        // Every character is Latin-1, so string offsets equal byte offsets.
        return Encoding.Latin1.GetBytes(pdf.ToString());
    }

    private static string PdfText(string value) => new string(value.Select(c => c is >= ' ' and <= '~' or >= '\u00a0' and <= '\u00ff' ? c : '?').ToArray())
        .Replace("\\", "\\\\").Replace("(", "\\(").Replace(")", "\\)");

    private static string Text(object? value) => value switch
    {
        null => "-",
        decimal d => d.ToString("#,##0.00", CultureInfo.InvariantCulture),
        DateOnly d => d.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture),
        DateTime d => d.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture),
        _ => Convert.ToString(value, CultureInfo.InvariantCulture) ?? ""
    };

    private static string Xml(string value) =>
        SecurityElement.Escape(new string(value.Where(System.Xml.XmlConvert.IsXmlChar).ToArray()));
}
