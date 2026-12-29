import { util } from '@kit.ArkTS';

export interface ZipEntryInput {
  path: string;
  data: Uint8Array;
}

export interface ZipDirectoryEntry {
  path: string;
  compressionMethod: number;
  crc32: number;
  compressedSize: number;
  uncompressedSize: number;
  localHeaderOffset: number;
}

let crcTableCache: Uint32Array | undefined = undefined;

function crcTable(): Uint32Array {
  if (crcTableCache !== undefined) {
    return crcTableCache;
  }
  const table = new Uint32Array(256);
  for (let index = 0; index < 256; index++) {
    let value = index;
    for (let bit = 0; bit < 8; bit++) {
      value = (value & 1) === 1 ? (0xEDB88320 ^ (value >>> 1)) : (value >>> 1);
    }
    table[index] = value >>> 0;
  }
  crcTableCache = table;
  return table;
}

export function crc32(data: Uint8Array): number {
  const table = crcTable();
  let crc = 0xFFFFFFFF;
  for (let index = 0; index < data.length; index++) {
    crc = (crc >>> 8) ^ table[(crc ^ data[index]) & 0xFF];
  }
  return (crc ^ 0xFFFFFFFF) >>> 0;
}

export function isSafeArchivePath(path: string): boolean {
  if (path.length === 0 || path.indexOf('\u0000') >= 0 || path.indexOf('\\') >= 0 ||
    path.startsWith('/')) {
    return false;
  }
  if (/^[A-Za-z]:/.test(path)) {
    return false;
  }
  const candidate = path.endsWith('/') ? path.substring(0, path.length - 1) : path;
  if (candidate.length === 0) {
    return false;
  }
  const segments = candidate.split('/');
  for (let index = 0; index < segments.length; index++) {
    const segment = segments[index];
    if (segment.length === 0 || segment === '.' || segment === '..') {
      return false;
    }
  }
  return true;
}

function utf8Encode(text: string): Uint8Array {
  return new util.TextEncoder().encodeInto(text);
}

function utf8Decode(bytes: Uint8Array): string {
  return util.TextDecoder.create('utf-8').decodeToString(bytes);
}

function writeU16(view: DataView, offset: number, value: number): void {
  view.setUint16(offset, value & 0xFFFF, true);
}

function writeU32(view: DataView, offset: number, value: number): void {
  view.setUint32(offset, value >>> 0, true);
}

function readU16(bytes: Uint8Array, offset: number): number {
  return bytes[offset] | (bytes[offset + 1] << 8);
}

function readU32(bytes: Uint8Array, offset: number): number {
  return (bytes[offset] | (bytes[offset + 1] << 8) |
    (bytes[offset + 2] << 16) | (bytes[offset + 3] << 24)) >>> 0;
}

/**
 * Deterministic ZIP writer with stored (uncompressed) entries and UTF-8 names.
 * The Android/Flutter/.NET importers read standard method-0 ZIP archives, so
 * this avoids depending on a platform zip directory walker for export.
 */
export class ZipStoreWriter {
  static encode(entries: ZipEntryInput[]): Uint8Array {
    const names: Uint8Array[] = [];
    let localTotal = 0;
    let centralTotal = 0;
    const now = new Date();
    const dosTime = (now.getHours() << 11) | (now.getMinutes() << 5) | (now.getSeconds() >> 1);
    const dosDate = ((Math.max(1980, now.getFullYear()) - 1980) << 9) |
      ((now.getMonth() + 1) << 5) | now.getDate();

    for (let index = 0; index < entries.length; index++) {
      const entry = entries[index];
      if (!isSafeArchivePath(entry.path) || entry.path.endsWith('/')) {
        throw new Error('备份包含不安全的文件路径：' + entry.path);
      }
      const name = utf8Encode(entry.path);
      names.push(name);
      localTotal += 30 + name.length + entry.data.length;
      centralTotal += 46 + name.length;
    }
    const total = localTotal + centralTotal + 22;
    const out = new Uint8Array(total);
    const view = new DataView(out.buffer);
    const offsets: number[] = [];
    let cursor = 0;
    for (let index = 0; index < entries.length; index++) {
      const entry = entries[index];
      const name = names[index];
      offsets.push(cursor);
      writeU32(view, cursor, 0x04034b50);
      writeU16(view, cursor + 4, 20);
      writeU16(view, cursor + 6, 0x0800);
      writeU16(view, cursor + 8, 0);
      writeU16(view, cursor + 10, dosTime);
      writeU16(view, cursor + 12, dosDate);
      writeU32(view, cursor + 14, crc32(entry.data));
      writeU32(view, cursor + 18, entry.data.length);
      writeU32(view, cursor + 22, entry.data.length);
      writeU16(view, cursor + 26, name.length);
      writeU16(view, cursor + 28, 0);
      out.set(name, cursor + 30);
      out.set(entry.data, cursor + 30 + name.length);
      cursor += 30 + name.length + entry.data.length;
    }
    const centralStart = cursor;
    for (let index = 0; index < entries.length; index++) {
      const entry = entries[index];
      const name = names[index];
      writeU32(view, cursor, 0x02014b50);
      writeU16(view, cursor + 4, 20);
      writeU16(view, cursor + 6, 20);
      writeU16(view, cursor + 8, 0x0800);
      writeU16(view, cursor + 10, 0);
      writeU16(view, cursor + 12, dosTime);
      writeU16(view, cursor + 14, dosDate);
      writeU32(view, cursor + 16, crc32(entry.data));
      writeU32(view, cursor + 20, entry.data.length);
      writeU32(view, cursor + 24, entry.data.length);
      writeU16(view, cursor + 28, name.length);
      writeU16(view, cursor + 30, 0);
      writeU16(view, cursor + 32, 0);
      writeU16(view, cursor + 34, 0);
      writeU16(view, cursor + 36, 0);
      writeU32(view, cursor + 38, 0);
      writeU32(view, cursor + 42, offsets[index]);
      out.set(name, cursor + 46);
      cursor += 46 + name.length;
    }
    const centralSize = cursor - centralStart;
    writeU32(view, cursor, 0x06054b50);
    writeU16(view, cursor + 4, 0);
    writeU16(view, cursor + 6, 0);
    writeU16(view, cursor + 8, entries.length);
    writeU16(view, cursor + 10, entries.length);
    writeU32(view, cursor + 12, centralSize);
    writeU32(view, cursor + 16, centralStart);
    writeU16(view, cursor + 20, 0);
    return out;
  }
}

/**
 * Reads the ZIP central directory to inspect names and sizes before any
 * extraction. Deflated entries (method 8) stay opaque here; actual bytes are
 * produced by the platform zlib extractor only after this safety check.
 */
export class ZipDirectoryReader {
  static read(bytes: Uint8Array): ZipDirectoryEntry[] {
    if (bytes.length < 22) {
      throw new Error('备份文件过短，不是有效的 ZIP 归档。');
    }
    let eocd = -1;
    const lower = Math.max(0, bytes.length - 65557);
    for (let offset = bytes.length - 22; offset >= lower; offset--) {
      if (readU32(bytes, offset) === 0x06054b50) {
        eocd = offset;
        break;
      }
    }
    if (eocd < 0) {
      throw new Error('备份文件缺少 ZIP 结束记录。');
    }
    const disk = readU16(bytes, eocd + 4);
    const centralDisk = readU16(bytes, eocd + 6);
    const entriesOnDisk = readU16(bytes, eocd + 8);
    const entryCount = readU16(bytes, eocd + 10);
    const centralSize = readU32(bytes, eocd + 12);
    const centralOffset = readU32(bytes, eocd + 16);
    if (disk !== 0 || centralDisk !== 0 || entriesOnDisk !== entryCount) {
      throw new Error('不支持分卷 ZIP 归档。');
    }
    if (entryCount === 0xFFFF || centralSize === 0xFFFFFFFF || centralOffset === 0xFFFFFFFF) {
      throw new Error('不支持 ZIP64 归档。');
    }
    if (centralOffset + centralSize > bytes.length) {
      throw new Error('ZIP 中央目录超出文件范围。');
    }
    const result: ZipDirectoryEntry[] = [];
    let cursor = centralOffset;
    for (let index = 0; index < entryCount; index++) {
      if (cursor + 46 > bytes.length || readU32(bytes, cursor) !== 0x02014b50) {
        throw new Error('ZIP 中央目录条目损坏。');
      }
      const flags = readU16(bytes, cursor + 8);
      const method = readU16(bytes, cursor + 10);
      const crc = readU32(bytes, cursor + 16);
      const compressedSize = readU32(bytes, cursor + 20);
      const uncompressedSize = readU32(bytes, cursor + 24);
      const nameLength = readU16(bytes, cursor + 28);
      const extraLength = readU16(bytes, cursor + 30);
      const commentLength = readU16(bytes, cursor + 32);
      const localOffset = readU32(bytes, cursor + 42);
      if ((flags & 0x0001) !== 0) {
        throw new Error('不支持加密的备份条目。');
      }
      if (nameLength === 0 || cursor + 46 + nameLength > bytes.length) {
        throw new Error('ZIP 条目名称损坏。');
      }
      const nameBytes = bytes.slice(cursor + 46, cursor + 46 + nameLength);
      const path = utf8Decode(nameBytes);
      if (!isSafeArchivePath(path)) {
        throw new Error('备份包包含不安全的文件路径：' + path);
      }
      if (localOffset + 30 > bytes.length || readU32(bytes, localOffset) !== 0x04034b50) {
        throw new Error('ZIP 条目的本地文件头无效：' + path);
      }
      result.push({
        path: path,
        compressionMethod: method,
        crc32: crc,
        compressedSize: compressedSize,
        uncompressedSize: uncompressedSize,
        localHeaderOffset: localOffset
      });
      cursor += 46 + nameLength + extraLength + commentLength;
    }
    return result;
  }
}
