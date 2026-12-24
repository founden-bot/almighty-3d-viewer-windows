// 3MF, and every other zipped file that carries its own picture (FreeCAD's): the ZIP, DEFLATE and the XML of the core format.
#include <algorithm>
#include <cstring>
#include <map>
#include "read.h"

namespace {
uint16_t u16(const uint8_t* p) { return (uint16_t)(p[0] | p[1] << 8); }
uint32_t u32(const uint8_t* p) { return p[0] | p[1] << 8 | p[2] << 16 | (uint32_t)p[3] << 24; }
uint64_t u64(const uint8_t* p) { return u32(p) | (uint64_t)u32(p + 4) << 32; }

struct Codes { uint16_t count[16] = {}, symbol[288] = {}; };
bool build(Codes& h, const uint8_t* lengths, int n) {
  std::memset(h.count, 0, sizeof h.count); for (int i = 0; i < n; i++) h.count[lengths[i]]++;
  int left = 1; for (int i = 1; i < 16; i++) { left = (left << 1) - h.count[i]; if (left < 0) return false; }
  uint16_t at[16]; at[1] = 0; for (int i = 1; i < 15; i++) at[i + 1] = (uint16_t)(at[i] + h.count[i]);
  for (int i = 0; i < n; i++) if (lengths[i]) h.symbol[at[lengths[i]]++] = (uint16_t)i;
  h.count[0] = 0; return true;
}
struct Bits {
  const uint8_t *p, *end; uint32_t hold = 0; int have = 0; bool out = false;
  int one() { if (!have) { if (p >= end) { out = true; return 0; } hold = *p++; have = 8; } int b = hold & 1; hold >>= 1; have--; return b; }
  int take(int n) { int v = 0; for (int i = 0; i < n; i++) v |= one() << i; return v; }
  int symbol(const Codes& h) { int code = 0, first = 0, index = 0; for (int l = 1; l < 16; l++) { code |= one(); int c = h.count[l]; if (code - c < first) return h.symbol[index + code - first]; index += c; first = (first + c) << 1; code <<= 1; if (out) return -1; } return -1; }
};
}  // namespace

bool inflate(const uint8_t* d, size_t n, std::vector<uint8_t>& out, size_t most) {
  static const uint16_t base[] = {3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258}, extra[] = {0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0};
  static const uint16_t far[] = {1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577}, farther[] = {0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13};
  Bits b{d, d + n}; bool last = false;
  while (!last) {
    last = b.one(); int kind = b.take(2); if (b.out) return false;
    if (kind == 0) {
      b.have = 0; if (b.end - b.p < 4) return false; size_t l = u16(b.p); if ((l ^ 0xffff) != u16(b.p + 2)) return false; b.p += 4;
      if ((size_t)(b.end - b.p) < l || out.size() + l > most) return false;
      out.insert(out.end(), b.p, b.p + l); b.p += l; continue;
    }
    if (kind == 3) return false;
    Codes text, way; uint8_t l[320] = {};
    if (kind == 1) { for (int i = 0; i < 288; i++) l[i] = i < 144 ? 8 : i < 256 ? 9 : i < 280 ? 7 : 8; if (!build(text, l, 288)) return false; for (int i = 0; i < 30; i++) l[i] = 5; if (!build(way, l, 30)) return false; }
    else {
      int nl = b.take(5) + 257, nd = b.take(5) + 1, nc = b.take(4) + 4; if (nl > 286 || nd > 30) return false;
      static const uint8_t order[] = {16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15}; for (int i = 0; i < nc; i++) l[order[i]] = (uint8_t)b.take(3);
      Codes c; if (!build(c, l, 19)) return false;
      std::memset(l, 0, sizeof l); int i = 0;
      while (i < nl + nd) {
        int s = b.symbol(c); if (s < 0) return false;
        if (s < 16) { l[i++] = (uint8_t)s; continue; }
        uint8_t v = 0; int r; if (s == 16) { if (!i) return false; v = l[i - 1]; r = 3 + b.take(2); } else r = s == 17 ? 3 + b.take(3) : 11 + b.take(7);
        if (i + r > nl + nd) return false;
        while (r--) l[i++] = v;
      }
      if (!build(text, l, nl) || !build(way, l + nl, nd)) return false;
    }
    while (true) {
      int s = b.symbol(text); if (s < 0 || b.out) return false;
      if (s < 256) { if (out.size() >= most) return false; out.push_back((uint8_t)s); continue; }
      if (s == 256) break;
      if ((s -= 257) >= 29) return false;
      size_t length = base[s] + b.take(extra[s]); int w = b.symbol(way); if (w < 0 || w >= 30) return false;
      size_t back = far[w] + b.take(farther[w]); if (back > out.size() || out.size() + length > most) return false;
      for (size_t i = 0, from = out.size() - back; i < length; i++) out.push_back(out[from + i]);
    }
  }
  return true;
}

namespace {
struct Zip {
  struct Entry { size_t at, packed, whole; int how; }; std::map<std::string, Entry> all; const uint8_t* d; size_t n;
  static std::string plain(std::string s) { for (auto& c : s) { if (c == '\\') c = '/'; if (c >= 'A' && c <= 'Z') c += 32; } return !s.empty() && s[0] == '/' ? s.substr(1) : s; }
  bool open() {
    if (n < 22) return false;
    size_t e = n - 22; while (u32(d + e) != 0x06054b50) { if (!e || n - e > 66000) return false; e--; }
    uint64_t count = u16(d + e + 10), at = u32(d + e + 16);
    if ((count == 0xffff || at == 0xffffffff) && e >= 20 && u32(d + e - 20) == 0x07064b50) { uint64_t z = u64(d + e - 12); if (z > n || n - z < 56 || u32(d + z) != 0x06064b50) return false; count = u64(d + z + 32); at = u64(d + z + 48); }
    for (uint64_t i = 0; i < count && i < 100000; i++) {
      if (at > n || n - at < 46 || u32(d + at) != 0x02014b50) return i > 0;
      size_t name = u16(d + at + 28), extra = u16(d + at + 30), note = u16(d + at + 32); if (n - at < 46 + name + extra + note) return i > 0;
      uint64_t packed = u32(d + at + 20), whole = u32(d + at + 24), local = u32(d + at + 42);
      for (size_t x = 0; x + 4 <= extra;) { const uint8_t* q = d + at + 46 + name + x; size_t l = u16(q + 2); if (x + 4 + l > extra) break; if (u16(q) == 1) { size_t k = 0; auto next = [&](uint64_t& v) { if (v == 0xffffffff && k + 8 <= l) { v = u64(q + 4 + k); k += 8; } }; next(whole); next(packed); next(local); } x += 4 + l; }
      if (local < n && n - local >= 30 && u32(d + local) == 0x04034b50 && !(u16(d + at + 8) & 1)) {
        uint64_t from = local + 30 + u16(d + local + 26) + u16(d + local + 28);
        if (from <= n && packed <= n - from) all[plain(std::string((const char*)d + at + 46, name))] = {(size_t)from, (size_t)packed, (size_t)whole, u16(d + at + 10)};
      }
      at += 46 + name + extra + note;
    }
    return !all.empty();
  }
  bool get(const std::string& name, std::vector<uint8_t>& out, size_t most) const {
    auto f = all.find(plain(name)); if (f == all.end() || f->second.whole > most) return false;
    const Entry& e = f->second; if (e.how == 0) { out.assign(d + e.at, d + e.at + e.packed); return true; }
    if (e.how != 8) return false;
    out.reserve(std::min(e.whole, e.packed * 1032 + 64)); return inflate(d + e.at, e.packed, out, most);
  }
};

struct Tag {
  const char *p, *end;  // the attributes
  bool find(const char* name, const char*& a, const char*& b) const {
    size_t l = std::strlen(name);
    for (const char* q = p; q + l + 2 < end; q++) if ((q == p || (unsigned char)q[-1] <= ' ' || q[-1] == ':') && !std::memcmp(q, name, l)) {
      const char* r = q + l; while (r < end && (unsigned char)*r <= ' ') r++;
      if (r >= end || *r != '=') continue;
      for (r++; r < end && (unsigned char)*r <= ' ';) r++;
      if (r >= end || (*r != '"' && *r != '\'')) continue;
      const char* s = (const char*)std::memchr(r + 1, *r, end - r - 1); if (!s) return false;
      a = r + 1; b = s; return true;
    }
    return false;
  }
  double number(const char* name, double d) const { const char *a, *b; if (!find(name, a, b)) return d; Words w{a, b}; double v; return w.number(v) ? v : d; }
  std::string text(const char* name) const { const char *a, *b; return find(name, a, b) ? std::string(a, b) : ""; }
  M4 transform() const { M4 m; const char *a, *b; if (!find("transform", a, b)) return m; Words w{a, b}; double v[12]; for (auto& x : v) { w.space(); if (!w.number(x)) return m; } for (int c = 0; c < 4; c++) for (int r = 0; r < 3; r++) m.m[c * 4 + r] = (float)v[c * 3 + r]; return m; }
};

struct Part { std::string path; long id; M4 at; long pid, pindex; };
struct Object { std::vector<V3> v; struct T { uint32_t a, b, c; long pid, p[3]; }; std::vector<T> t; std::vector<Part> parts; long pid = -1, pindex = 0; };
struct File { std::map<long, Object> objects; std::map<long, std::vector<uint32_t>> colours; std::vector<Part> build; };

bool parse(const std::vector<uint8_t>& x, const std::string& path, File& f) {
  const char *p = (const char*)x.data(), *end = p + x.size(); Object* o = nullptr; std::vector<uint32_t>* c = nullptr; size_t total = 0;
  auto colour = [](const std::string& s) { uint32_t v[4] = {255, 255, 255, 255}; for (int i = 0; i < 4; i++) if (s.size() >= (size_t)(3 + i * 2)) v[i] = (uint32_t)std::strtoul(s.substr(1 + i * 2, 2).c_str(), nullptr, 16); return pack(linear(v[0] / 255.f), linear(v[1] / 255.f), linear(v[2] / 255.f), v[3] / 255.f); };
  while (p < end) {
    p = (const char*)std::memchr(p, '<', end - p); if (!p || ++p >= end) break;
    if (*p == '!' && end - p > 3 && !std::memcmp(p, "!--", 3)) { static const char close[] = "-->"; p = std::search(p, end, close, close + 3); continue; }
    const char* stop = (const char*)std::memchr(p, '>', end - p); if (!stop) break;
    const char* name = p; bool leaving = *p == '/'; if (leaving) name++;
    const char* q = name; while (q < stop && (unsigned char)*q > ' ' && *q != '/') { if (*q == ':') name = q + 1; q++; }
    std::string_view tag(name, q - name); Tag at{q, stop}; p = stop + 1;
    if (leaving) { if (tag == "object") o = nullptr; if (tag == "basematerials" || tag == "colorgroup") c = nullptr; continue; }
    if (tag == "vertex") { if (o) o->v.push_back({(float)at.number("x", 0), (float)at.number("y", 0), (float)at.number("z", 0)}); }
    else if (tag == "triangle") {
      if (!o) continue;
      if (++total > MOST_TRIANGLES) return false;
      double a = at.number("v1", -1), b = at.number("v2", -1), d = at.number("v3", -1); if (a < 0 || b < 0 || d < 0 || a > 4e9 || b > 4e9 || d > 4e9) continue;
      long p1 = (long)at.number("p1", -1); o->t.push_back({(uint32_t)a, (uint32_t)b, (uint32_t)d, (long)at.number("pid", -1), {p1, (long)at.number("p2", p1), (long)at.number("p3", p1)}});
    } else if (tag == "object") { std::string t = at.text("type"); Object n; n.pid = (long)at.number("pid", -1); n.pindex = (long)at.number("pindex", 0); long id = (long)at.number("id", -1); f.objects[id] = n; o = &f.objects[id]; if (t == "support") o = nullptr; }
    else if (tag == "component" || tag == "item") { std::string to = at.text("path"); Part n{to.empty() ? path : Zip::plain(to), (long)at.number("objectid", -1), at.transform(), -1, 0}; if (tag == "item") f.build.push_back(n); else if (o) o->parts.push_back(n); }
    else if (tag == "basematerials" || tag == "colorgroup") c = &f.colours[(long)at.number("id", -1)];
    else if (tag == "base") { if (c) c->push_back(colour(at.text("displaycolor"))); }
    else if (tag == "color") { if (c) c->push_back(colour(at.text("color"))); }
  }
  return true;
}

struct Builder {
  const Zip& zip; Model& m; std::map<std::string, File> files; size_t calls = 0;
  File* file(const std::string& path) {
    auto f = files.find(path); if (f != files.end()) return &f->second;
    std::vector<uint8_t> x; if (files.size() > 2000 || !zip.get(path, x, (size_t)1 << 30)) return nullptr;
    File& n = files[path]; return parse(x, path, n) ? &n : nullptr;
  }
  bool place(const Part& part, const M4& at, int depth) {
    if (depth > 16 || ++calls > 200000) return false;
    File* f = file(part.path); if (!f) return true;
    auto it = f->objects.find(part.id); if (it == f->objects.end()) return true;
    const Object& o = it->second; M4 here = at * part.at;
    auto colour = [&](long pid, long p) { auto g = f->colours.find(pid); return g != f->colours.end() && p >= 0 && (size_t)p < g->second.size() ? g->second[p] : 0xffffffff; };
    for (auto& t : o.t) {
      if (t.a >= o.v.size() || t.b >= o.v.size() || t.c >= o.v.size()) continue;
      if (m.triangles.size() >= MOST_TRIANGLES) return false;
      long pid = t.pid >= 0 ? t.pid : o.pid; uint32_t c[3]; for (int i = 0; i < 3; i++) c[i] = colour(pid, t.p[i] >= 0 ? t.p[i] : o.pindex);
      face(m, here.point(o.v[t.a]), here.point(o.v[t.b]), here.point(o.v[t.c]), 0, c[0], c[1], c[2]);
    }
    for (auto& p : o.parts) if (!place(p, here, depth + 1)) return false;
    return true;
  }
};
}  // namespace

bool read3mf(const uint8_t* d, size_t n, Model& m) {
  Zip zip; zip.d = d; zip.n = n; if (!zip.open()) return false;
  std::vector<uint8_t> x;
  if (!m.shapes) for (const char* own : {"metadata/plate_1.png", "metadata/thumbnail.png", "thumbnails/thumbnail.png", "metadata/top_1.png"}) { x.clear(); if (zip.get(own, x, 64 << 20) && decodeImage(x.data(), x.size(), m.own) && m.own.width >= 64 && m.own.height >= 64) return true; m.own = Pixels{}; }
  std::string root; for (auto& e : zip.all) if (e.first.size() > 6 && e.first.compare(e.first.size() - 6, 6, ".model") == 0 && (root.empty() || e.first == "3d/3dmodel.model")) root = e.first;
  if (root.empty()) return false;
  m.zUp = true; Builder b{zip, m, {}}; File* f = b.file(root); if (!f) return false;
  std::vector<Part> build = f->build; if (build.empty()) for (auto& o : f->objects) build.push_back({root, o.first, {}, -1, 0});
  for (auto& p : build) if (!b.place(p, {}, 0)) return false;
  return !m.triangles.empty();
}
