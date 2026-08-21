// Streaming asar extractor that handles archives > 2GB (bypasses @electron/asar's
// Buffer.alloc(dataSize) overflow bug in extractAll).
// 用法: node extract_stream.js [asar路径] [输出目录]
//   默认: ../resources/app.asar → ./extracted
const fs = require('fs');
const path = require('path');
const asar = require('@electron/asar');

const ARCHIVE = process.argv[2] || path.join(__dirname, '..', 'resources', 'app.asar');
const DEST = process.argv[3] || path.join(__dirname, 'extracted');
const UNPACKED_DIR = ARCHIVE + '.unpacked';
const CHUNK = 32 * 1024 * 1024; // 32MB

const raw = asar.getRawHeader(ARCHIVE);
const header = JSON.parse(raw.headerString);
const dataStart = 8 + raw.headerSize;

const fd = fs.openSync(ARCHIVE, 'r');
const buf = Buffer.alloc(CHUNK);

let count = 0;
let totalBytes = 0;

function copyRange(outPath, size, pos) {
  const outFd = fs.openSync(outPath, 'w');
  try {
    let remaining = size;
    let cur = pos;
    while (remaining > 0) {
      const n = Math.min(CHUNK, remaining);
      const read = fs.readSync(fd, buf, 0, n, cur);
      if (read <= 0) throw new Error(`unexpected EOF at ${cur} (remaining ${remaining})`);
      let written = 0;
      while (written < read) {
        written += fs.writeSync(outFd, buf, written, read - written);
      }
      remaining -= read;
      cur += read;
    }
  } finally {
    fs.closeSync(outFd);
  }
}

function copyFile(src, outPath) {
  const inFd = fs.openSync(src, 'r');
  const outFd = fs.openSync(outPath, 'w');
  try {
    const size = fs.fstatSync(inFd).size;
    let remaining = size;
    let cur = 0;
    while (remaining > 0) {
      const n = Math.min(CHUNK, remaining);
      const read = fs.readSync(inFd, buf, 0, n, cur);
      if (read <= 0) throw new Error(`unexpected EOF copying ${src}`);
      let written = 0;
      while (written < read) {
        written += fs.writeSync(outFd, buf, written, read - written);
      }
      remaining -= read;
      cur += read;
    }
  } finally {
    fs.closeSync(inFd);
    fs.closeSync(outFd);
  }
}

function walk(node, relPath) {
  for (const [name, child] of Object.entries(node.files || {})) {
    const p = relPath ? relPath + '/' + name : name;
    const outPath = path.join(DEST, p);
    if (child.files) {
      fs.mkdirSync(outPath, { recursive: true });
      walk(child, p);
    } else if (child.link !== undefined) {
      // recreate link as a copy of the target content
      const linkRel = child.link.replace(/^\//, '');
      const target = path.join(DEST, linkRel);
      fs.mkdirSync(path.dirname(outPath), { recursive: true });
      copyFile(target, outPath);
      count++;
    } else if (child.unpacked) {
      fs.mkdirSync(path.dirname(outPath), { recursive: true });
      copyFile(path.join(UNPACKED_DIR, p), outPath);
      count++;
    } else {
      fs.mkdirSync(path.dirname(outPath), { recursive: true });
      const pos = dataStart + parseInt(child.offset, 10);
      copyRange(outPath, child.size, pos);
      count++;
      totalBytes += child.size;
      if (count % 500 === 0) {
        console.log(`... ${count} files, ${(totalBytes / 1048576).toFixed(0)} MB`);
      }
    }
  }
}

console.log('Archive:', ARCHIVE);
console.log('Data section starts at:', dataStart);
fs.mkdirSync(DEST, { recursive: true });
walk(header, '');
fs.closeSync(fd);
console.log(`DONE: ${count} files, ${(totalBytes / 1048576).toFixed(0)} MB extracted to ${DEST}`);
