// STL, OBJ, PLY, OFF, and the pictures that .blend and G-code files carry.
#include <algorithm>
#include <cstring>
#include "read.h"

bool Words::number(double& out) {
  gap(); const char* s = p; bool minus = false; if (p < end && (*p == '-' || *p == '+')) minus = *p++ == '-';
  double v = 0; bool any = false; while (p < end && *p >= '0' && *p <= '9') { v = v * 10 + (*p++ - '0'); any = true; }
  if (p < end && *p == '.') { p++; double f = 0.1; while (p < end && *p >= '0' && *p <= '9') { v += (*p++ - '0') * f; f *= 0.1; any = true; } }
  if (!any) { p = s; return false; }
  if (p < end && (*p == 'e' || *p == 'E')) {
    const char* back = p++; bool m = false; if (p < end && (*p == '-' || *p == '+')) m = *p++ == '-';
    int e = 0; bool d = false; while (p < end && *p >= '0' && *p <= '9') { e = std::min(400, e * 10 + (*p++ - '0')); d = true; }
    if (d) v *= std::pow(10.0, m ? -e : e); else p = back;
  }
  out = minus ? -v : v; return true;
}

namespace {
template <class T> T get(const uint8_t* p) { T v; std::memcpy(&v, p, sizeof v); return v; }
template <class T> T swapped(const uint8_t* p) { uint8_t b[sizeof(T)]; for (size_t i = 0; i < sizeof(T); i++) b[i] = p[sizeof(T) - 1 - i]; T v; std::memcpy(&v, b, sizeof v); return v; }
bool same(const char* p, const char* end, const char* w) { size_t l = std::strlen(w); return (size_t)(end - p) >= l && !std::memcmp(p, w, l); }
bool has(const char* p, const char* end, std::string_view w) { return std::string_view(p, end - p).find(w) != std::string_view::npos; }
}  // namespace

bool readStl(const uint8_t* d, size_t n, Model& m) {
  m.zUp = true;
  if (n >= 84) {
    size_t count = get<uint32_t>(d + 80);
    if (count > 0 && count <= MOST_TRIANGLES && 84 + count * 50 <= n && (84 + count * 50 + 4096 >= n || !same((const char*)d, (const char*)d + n, "solid"))) {
      m.triangles.reserve(count);
      // Materialise Magics writes its colours in the two spare bytes, and says so in the header.
      bool magics = false; for (size_t i = 0; i + 6 <= 80; i++) if (!std::memcmp(d + i, "COLOR=", 6)) magics = true;
      for (size_t i = 0; i < count; i++) {
        const uint8_t* q = d + 84 + i * 50; V3 v[3]; for (int k = 0; k < 3; k++) v[k] = {get<float>(q + 12 + k * 12), get<float>(q + 16 + k * 12), get<float>(q + 20 + k * 12)};
        uint16_t c = get<uint16_t>(q + 48); uint32_t colour = 0xffffffff;
        if (magics ? !(c & 0x8000) : (c & 0x8000)) { float a = (c & 31) / 31.f, g = (c >> 5 & 31) / 31.f, b = (c >> 10 & 31) / 31.f; colour = magics ? pack(linear(a), linear(g), linear(b), 1) : pack(linear(b), linear(g), linear(a), 1); }
        face(m, v[0], v[1], v[2], 0, colour, colour, colour);
      }
      return !m.triangles.empty();
    }
  }
  Words w{(const char*)d, (const char*)d + n}; w.space();
  if (!same(w.p, w.end, "solid")) return false;
  V3 v[3]; int have = 0;
  while (!w.atEnd()) {
    w.space();
    if (same(w.p, w.end, "vertex")) {
      w.p += 6; double a[3]; if (!w.number(a[0]) || !w.number(a[1]) || !w.number(a[2])) return false;
      v[have++] = {(float)a[0], (float)a[1], (float)a[2]};
      if (have == 3) { have = 0; if (m.triangles.size() >= MOST_TRIANGLES) return false; face(m, v[0], v[1], v[2]); }
    }
    w.line();
  }
  return !m.triangles.empty();
}

bool readObj(const uint8_t* d, size_t n, Model& m) {
  std::vector<V3> v, vn; std::vector<uint32_t> colour; Words w{(const char*)d, (const char*)d + n};
  struct At { long p, n; }; std::vector<At> f; size_t strange = 0;
  auto place = [](double x, size_t count) -> long { long i = (long)x; return i > 0 ? i - 1 : i < 0 ? (long)count + i : -1; };
  while (!w.atEnd()) {
    w.gap(); const char* p = w.p; char a = p < w.end ? p[0] : 0, b = p + 1 < w.end ? p[1] : 0;
    if (a == 'v' && (b == ' ' || b == '\t')) {
      w.p += 1; double x[6]; int k = 0; while (k < 6 && w.number(x[k])) k++;
      if (k < 3) return false;
      v.push_back({(float)x[0], (float)x[1], (float)x[2]});
      if (k == 6 && x[3] >= 0 && x[4] >= 0 && x[5] >= 0 && x[3] <= 1 && x[4] <= 1 && x[5] <= 1) { colour.resize(v.size() - 1, 0xffffffff); colour.push_back(pack(linear((float)x[3]), linear((float)x[4]), linear((float)x[5]), 1)); }
    } else if (a == 'v' && b == 'n') { w.p += 2; double x[3]; if (w.number(x[0]) && w.number(x[1]) && w.number(x[2])) vn.push_back({(float)x[0], (float)x[1], (float)x[2]}); }
    else if (a == 'f' && (b == ' ' || b == '\t')) {
      w.p += 1; f.clear(); double x;
      while (f.size() < 4096 && w.number(x)) {
        At at{place(x, v.size()), -1};
        if (w.p < w.end && *w.p == '/') { w.p++; if (w.p < w.end && *w.p != '/') w.number(x); if (w.p < w.end && *w.p == '/') { w.p++; if (w.number(x)) at.n = place(x, vn.size()); } }
        f.push_back(at);
      }
      for (size_t i = 2; i < f.size(); i++) {
        At t[3] = {f[0], f[i - 1], f[i]}; bool ok = true; for (auto& q : t) if (q.p < 0 || (size_t)q.p >= v.size()) ok = false;
        if (!ok) continue;
        if (m.triangles.size() >= MOST_TRIANGLES) return false;
        auto c = [&](long i2) { return (size_t)i2 < colour.size() ? colour[i2] : 0xffffffff; }; size_t before = m.triangles.size();
        face(m, v[t[0].p], v[t[1].p], v[t[2].p], 0, c(t[0].p), c(t[1].p), c(t[2].p));
        if (m.triangles.size() > before && t[0].n >= 0 && t[1].n >= 0 && t[2].n >= 0 && (size_t)std::max({t[0].n, t[1].n, t[2].n}) < vn.size()) for (int k = 0; k < 3; k++) if (finite3(vn[t[k].n])) m.triangles.back().c[k].n = unit(vn[t[k].n]);
      }
    } else if (a && a != '\n' && a != '#' && !(a >= 'a' && a <= 'z')) { if (++strange > 50 && v.empty()) return false; }
    w.line();
  }
  return !m.triangles.empty();
}

bool readPly(const uint8_t* d, size_t n, Model& m) {
  struct Property { std::string name; int type = 0, count = 0; bool list = false; }; struct Element { std::string name; size_t count = 0; std::vector<Property> of; };
  auto type = [](const std::string& t) { static const std::pair<const char*, int> all[] = {{"char", 1}, {"int8", 1}, {"uchar", 2}, {"uint8", 2}, {"short", 3}, {"int16", 3}, {"ushort", 4}, {"uint16", 4}, {"int", 5}, {"int32", 5}, {"uint", 6}, {"uint32", 6}, {"float", 7}, {"float32", 7}, {"double", 8}, {"float64", 8}}; for (auto& a : all) if (t == a.first) return a.second; return 0; };
  static const int wide[] = {0, 1, 1, 2, 2, 4, 4, 4, 8};
  Words w{(const char*)d, (const char*)d + n}; w.line(); std::vector<Element> all; int how = -1;
  while (true) {
    if (w.atEnd()) return false;
    std::string a = w.word();
    if (a == "format") { std::string f = w.word(); how = f == "ascii" ? 0 : f == "binary_little_endian" ? 1 : f == "binary_big_endian" ? 2 : -1; }
    else if (a == "element") { Element e; e.name = w.word(); double c = 0; w.number(c); if (c < 0 || c > 4e8) return false; e.count = (size_t)c; all.push_back(e); }
    else if (a == "property") {
      if (all.empty()) return false;
      Property p; std::string t = w.word(); if (t == "list") { p.list = true; p.count = type(w.word()); t = w.word(); if (!p.count) return false; }
      p.type = type(t); p.name = w.word(); if (!p.type) return false; all.back().of.push_back(p);
    } else if (a == "end_header") { w.line(); break; }
    w.line();
  }
  if (how < 0) return false;
  const uint8_t *p = (const uint8_t*)w.p, *end = d + n;
  auto value = [&](int t, double& out) -> bool {
    if (how == 0) { Words q{(const char*)p, (const char*)end}; q.space(); bool ok = q.number(out); p = (const uint8_t*)q.p; return ok; }
    if (end - p < wide[t]) return false;
    bool s = how == 2;
    switch (t) { case 1: out = (int8_t)*p; break; case 2: out = *p; break; case 3: out = s ? swapped<int16_t>(p) : get<int16_t>(p); break; case 4: out = s ? swapped<uint16_t>(p) : get<uint16_t>(p); break; case 5: out = s ? swapped<int32_t>(p) : get<int32_t>(p); break; case 6: out = s ? swapped<uint32_t>(p) : get<uint32_t>(p); break; case 7: out = s ? swapped<float>(p) : get<float>(p); break; default: out = s ? swapped<double>(p) : get<double>(p); }
    p += wide[t]; return true;
  };
  std::vector<V3> v, vn; std::vector<uint32_t> colour; bool normals = false, colours = false;
  for (auto& e : all) {
    if (e.of.empty()) continue;
    bool vertex = e.name == "vertex", faces = e.name == "face";
    // Which numbers of a vertex are which; a splat (f_dc_0) has no surface to draw here.
    std::vector<int> role; for (auto& q : e.of) { static const char* names[] = {"x", "y", "z", "nx", "ny", "nz", "red", "green", "blue", "f_dc_0"}; int r = -1; for (int i = 0; i < 10; i++) if (q.name == names[i]) r = i; if (vertex && r == 9) return false; if (vertex && r >= 3 && r < 6) normals = true; if (vertex && r >= 6) colours = true; role.push_back(r); }
    if (vertex) v.reserve(std::min(e.count, n));
    std::vector<long> f;
    for (size_t i = 0; i < e.count; i++) {
      double x[9] = {0, 0, 0, 0, 0, 0, 1, 1, 1};
      for (size_t k = 0; k < e.of.size(); k++) {
        auto& q = e.of[k]; double c = 1, a = 0; if (q.list && (!value(q.count, c) || c < 0 || c > 1e7)) return false;
        bool index = faces && q.list && (q.name == "vertex_indices" || q.name == "vertex_index"); if (index) f.clear();
        for (size_t j = 0; j < (size_t)c; j++) { if (!value(q.type, a)) return false; if (index) f.push_back(a >= 0 && a < 4e8 ? (long)a : -1); }
        if (vertex && role[k] >= 0 && role[k] < 9) x[role[k]] = role[k] >= 6 && q.type < 7 ? linear((float)(a / (q.type <= 2 ? 255. : 65535.))) : a;
      }
      if (vertex) { v.push_back({(float)x[0], (float)x[1], (float)x[2]}); if (normals) vn.push_back(unit({(float)x[3], (float)x[4], (float)x[5]})); if (colours) colour.push_back(pack((float)x[6], (float)x[7], (float)x[8], 1)); }
      if (faces) for (size_t j = 2; j < f.size(); j++) {
        long t[3] = {f[0], f[j - 1], f[j]}; if (std::min({t[0], t[1], t[2]}) < 0 || (size_t)std::max({t[0], t[1], t[2]}) >= v.size()) continue;
        if (m.triangles.size() >= MOST_TRIANGLES) return false;
        auto c = [&](long q) { return colours ? colour[q] : 0xffffffff; }; size_t before = m.triangles.size();
        face(m, v[t[0]], v[t[1]], v[t[2]], 0, c(t[0]), c(t[1]), c(t[2]));
        if (normals && m.triangles.size() > before) for (int q = 0; q < 3; q++) if (finite3(vn[t[q]]) && dot(vn[t[q]], vn[t[q]]) > 0.5f) m.triangles.back().c[q].n = vn[t[q]];
      }
    }
  }
  return !m.triangles.empty();
}

bool readOff(const uint8_t* d, size_t n, Model& m) {
  Words w{(const char*)d, (const char*)d + n}; m.zUp = true; bool c = *w.p == 'C', nn = *w.p == 'N'; while (w.p < w.end && *w.p != 'F') w.p++;
  while (w.p < w.end && *w.p == 'F') w.p++;
  auto skip = [&] { w.space(); while (w.p < w.end && *w.p == '#') { w.line(); w.space(); } };
  double a, b, e; skip(); if (!w.number(a) || !w.number(b) || !w.number(e) || a < 3 || b < 1 || a > (double)n || b > (double)n) return false;
  std::vector<V3> v; std::vector<uint32_t> colour;
  for (size_t i = 0; i < (size_t)a; i++) {
    skip(); double x[7]; int k = 0; while (k < 7 && w.number(x[k])) k++;
    if (k < 3) return false;
    v.push_back({(float)x[0], (float)x[1], (float)x[2]}); double s = c && k >= 6 && std::max({x[3], x[4], x[5]}) > 1 ? 255 : 1;
    colour.push_back(c && !nn && k >= 6 ? pack(linear((float)(x[3] / s)), linear((float)(x[4] / s)), linear((float)(x[5] / s)), 1) : 0xffffffff); w.line();
  }
  for (size_t i = 0; i < (size_t)b; i++) {
    skip(); double k; if (!w.number(k) || k < 0 || k > 4096) break;
    std::vector<size_t> f; double x; for (int j = 0; j < (int)k; j++) if (w.number(x) && x >= 0 && x < (double)v.size()) f.push_back((size_t)x);
    for (size_t j = 2; j < f.size(); j++) { if (m.triangles.size() >= MOST_TRIANGLES) return false; face(m, v[f[0]], v[f[j - 1]], v[f[j]], 0, colour[f[0]], colour[f[j - 1]], colour[f[j]]); }
    w.line();
  }
  return !m.triangles.empty();
}

bool readBlend(const uint8_t* d, size_t n, Model& m) {
  // The picture Blender saves in front of everything else: a block named TEST with its width, height and rows from the bottom.
  if (n < 24) return false;
  bool big = d[7] == '1' && d[8] == '7', eight = big || d[7] == '-'; size_t at = big ? 17 : 12, head = big ? 32 : eight ? 24 : 20;
  if (!big && d[8] == 'V') return false;  // a big-endian machine's
  for (int i = 0; i < 4096 && at + head <= n; i++) {
    uint64_t length = big ? get<uint64_t>(d + at + 16) : get<uint32_t>(d + at + 4);
    if (length > n - at - head) return false;
    if (!std::memcmp(d + at, "TEST", 4)) {
      if (length < 8) return false;
      int w = get<int32_t>(d + at + head), h = get<int32_t>(d + at + head + 4);
      if (w <= 0 || h <= 0 || w > 4096 || h > 4096 || (uint64_t)w * h * 4 + 8 > length) return false;
      m.own.width = w; m.own.height = h; m.own.rgba.resize((size_t)w * h * 4);
      for (int y = 0; y < h; y++) std::memcpy(&m.own.rgba[(size_t)y * w * 4], d + at + head + 8 + (size_t)(h - 1 - y) * w * 4, (size_t)w * 4);
      return true;
    }
    if (!std::memcmp(d + at, "ENDB", 4)) return false;
    at += head + (size_t)length;
  }
  return false;
}

bool readGcode(const uint8_t* d, size_t n, Model& m) {
  size_t best = 0; std::vector<uint8_t> picture;
  auto take = [&](const uint8_t* q, size_t l) { if (l > best && l > 8 && ((q[0] == 0x89 && q[1] == 'P') || (q[0] == 0xff && q[1] == 0xd8))) { best = l; picture.assign(q, q + l); } };
  if (!std::memcmp(d, "GCDE", 4)) {  // Prusa's binary G-code
    size_t at = 10, sum = get<uint16_t>(d + 8) == 1 ? 4 : 0;
    while (at + 14 <= n) {
      uint16_t type = get<uint16_t>(d + at), pressed = get<uint16_t>(d + at + 2); if (type > 5) break;
      size_t length = get<uint32_t>(d + at + (pressed ? 8 : 4)), head = pressed ? 12 : 8, extra = type == 5 ? 6 : 2;
      if (at + head + extra + length > n) break;
      if (type == 5 && !pressed) take(d + at + head + extra, length);
      if (type == 1) break;
      at += head + extra + length + sum;
    }
  } else {
    // "; thumbnail begin 220x124 1234", base64 in comments, "; thumbnail end". Slicers write them in the first part of the file.
    const char *p = (const char*)d, *end = p + std::min(n, (size_t)4 << 20); size_t lines = 0;
    while (p < end && lines++ < 60000) {
      const char* stop = (const char*)std::memchr(p, '\n', end - p); if (!stop) stop = end;
      const char* mark = nullptr; if (*p == ';') for (const char* q = p; q + 15 < stop && q < p + 24; q++) if (!std::memcmp(q, "thumbnail", 9)) { mark = q; break; }
      if (mark && has(mark, stop, " begin")) {
        std::vector<uint8_t> out; uint32_t bits = 0; int have = 0; p = stop < end ? stop + 1 : end;
        while (p < end) {
          stop = (const char*)std::memchr(p, '\n', end - p); if (!stop) stop = end;
          if (*p != ';' || has(p, stop, "thumbnail")) break;
          for (const char* q = p + 1; q < stop; q++) {
            int c = *q >= 'A' && *q <= 'Z' ? *q - 'A' : *q >= 'a' && *q <= 'z' ? *q - 'a' + 26 : *q >= '0' && *q <= '9' ? *q - '0' + 52 : *q == '+' ? 62 : *q == '/' ? 63 : -1; if (c < 0) continue;
            bits = bits << 6 | (uint32_t)c; have += 6; if (have >= 8) { have -= 8; out.push_back((uint8_t)(bits >> have)); }
          }
          p = stop < end ? stop + 1 : end;
        }
        if (!out.empty()) take(out.data(), out.size());
      }
      p = stop < end ? stop + 1 : end;
    }
  }
  return best && decodeImage(picture.data(), picture.size(), m.own) && m.own.width > 0;
}
