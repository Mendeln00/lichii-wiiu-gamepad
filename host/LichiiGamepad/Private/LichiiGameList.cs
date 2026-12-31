// Reads what Lichii keeps about the games of its list: name, title ID and cover image, for the game picker (#19).
// Lichii writes cache/game_list/scan.v1 with Qt's QDataStream. This follows src/qt_common/game_list/scan_cache.h of
// build 817, format version 6. Nobody promises that format, so any other version counts as unreadable.
// C# 5: Windows PowerShell 5.1 compiles it with the compiler of .NET Framework.
using System;
using System.Collections.Generic;
using System.IO;
using System.Text;

namespace LichiiGamepad
{
    public sealed class LichiiGameRow
    {
        // As Lichii writes it, with forward slashes.
        public string Path;
        public string Name;
        public string TitleId;
        // The cover as JPEG, 256 x 256. Empty when Lichii found none.
        public byte[] Icon;
    }

    public sealed class LichiiGameList
    {
        private const uint Magic = 0x4C58474C;
        public const uint Version = 6;

        private readonly byte[] data;
        private int position;
        private readonly List<LichiiGameRow> rows = new List<LichiiGameRow>();

        private LichiiGameList(byte[] data) { this.data = data; }

        // The games in the text of scan.v1. Throws InvalidDataException when the format is not the known one.
        public static LichiiGameRow[] Read(byte[] data)
        {
            LichiiGameList list = new LichiiGameList(data);
            if (list.UInt32() != Magic) { throw new InvalidDataException("not a game list of Lichii"); }
            uint version = list.UInt32();
            if (version != Version) { throw new InvalidDataException("format version " + version + ", known is " + Version); }
            list.Bytes(); // context
            list.Bytes(); // dependencies
            list.Bytes(); // firmware
            list.Each(delegate { list.Skip(8); list.Bytes(); }); // storage_titles
            list.Each(list.Source);
            if (list.position != data.Length) { throw new InvalidDataException("unexpected data at the end"); }
            return list.rows.ToArray();
        }

        private void Source()
        {
            Text(); // path
            Skip(1); // deep_scan
            Each(delegate
            {
                Text();
                Skip(16 + 1); // stamp, present
                Each(delegate { Text(); }); // directories
                Each(delegate { Text(); }); // files
            });
            Each(delegate { Text(); GameFile(); });
            Each(Row); // installed_rows
            Each(delegate { Text(); }); // watch_paths
            Each(delegate { Text(); }); // watch_files
        }

        private void GameFile()
        {
            Skip(16); // stamp
            Each(delegate { Text(); Skip(16); }); // sidecars
            Skip(1); // rebuild_manual
            Each(Slice); // tickets
            Each(delegate
            {
                Slice();
                Skip(8 + 4); // title_id, version
                Text(); // version_string
                Skip(1 + 1); // title_type, content_type
            });
            Each(delegate { Skip(8); }); // manual_titles
            Each(Row);
        }

        private void Slice()
        {
            Skip(8 + 8); // offset, size
            Text(); // name
        }

        private void Row()
        {
            LichiiGameRow row = new LichiiGameRow();
            row.Path = Text();
            row.Name = Text();
            Text(); // file_type
            Text(); // patches
            Text(); // version
            Text(); // missing_key_reason
            row.Icon = Bytes();
            Bytes(); // configuration
            row.TitleId = UInt32().ToString("X8") + UInt32().ToString("X8");
            Skip(8 + 3); // size, switch2, loose, can_forward
            rows.Add(row);
        }

        // QList and QMap: the number of entries, then the entries.
        private void Each(Action entry)
        {
            uint count = UInt32();
            for (uint i = 0; i < count; i++) { entry(); }
        }

        private void Skip(int length)
        {
            if (length < 0 || length > data.Length - position) { throw new InvalidDataException("the data ends too early"); }
            position += length;
        }

        // Big-endian, as QDataStream writes it.
        private uint UInt32()
        {
            int at = position;
            Skip(4);
            return (uint)(data[at] << 24 | data[at + 1] << 16 | data[at + 2] << 8 | data[at + 3]);
        }

        // Length in bytes, then the data. 0xFFFFFFFF stands for a null value.
        private byte[] Bytes()
        {
            uint length = UInt32();
            if (length == 0xFFFFFFFF) { return new byte[0]; }
            int at = position;
            Skip(length > int.MaxValue ? -1 : (int)length);
            byte[] bytes = new byte[length];
            Array.Copy(data, at, bytes, 0, bytes.Length);
            return bytes;
        }

        private string Text() { return Encoding.BigEndianUnicode.GetString(Bytes()); }
    }
}
