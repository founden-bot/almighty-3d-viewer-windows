#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <string>
#include <string_view>
#include <vector>
#include "picture.h"

struct V3 { float x = 0, y = 0, z = 0; };
inline V3 operator+(V3 a, V3 b) { return {a.x + b.x, a.y + b.y, a.z + b.z}; }
inline V3 operator-(V3 a, V3 b) { return {a.x - b.x, a.y - b.y, a.z - b.z}; }
inline V3 operator*(V3 a, float s) { return {a.x * s, a.y * s, a.z * s}; }
inline float dot(V3 a, V3 b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
inline V3 cross(V3 a, V3 b) { return {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x}; }
inline V3 unit(V3 a) { float l = std::sqrt(dot(a, a)); return l > 1e-20f ? a * (1 / l) : V3{0, 0, 0}; }
inline bool finite3(V3 a) { return std::isfinite(a.x) && std::isfinite(a.y) && std::isfinite(a.z); }

// Column-major, as glTF writes it.
struct M4 {
  std::array<float, 16> m{1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1};
  V3 point(V3 p) const { return {m[0] * p.x + m[4] * p.y + m[8] * p.z + m[12], m[1] * p.x + m[5] * p.y + m[9] * p.z + m[13], m[2] * p.x + m[6] * p.y + m[10] * p.z + m[14]}; }
  V3 way(V3 p) const { return {m[0] * p.x + m[4] * p.y + m[8] * p.z, m[1] * p.x + m[5] * p.y + m[9] * p.z, m[2] * p.x + m[6] * p.y + m[10] * p.z}; }
};
inline M4 operator*(const M4& a, const M4& b) {
  M4 r;
  for (int c = 0; c < 4; c++) for (int i = 0; i < 4; i++) { float s = 0; for (int k = 0; k < 4; k++) s += a.m[k * 4 + i] * b.m[c * 4 + k]; r.m[c * 4 + i] = s; }
  return r;
}

struct Material {
  float r = 0.38f, g = 0.40f, b = 0.43f, a = 1;  // linear light
  int texture = -1;
  bool twoSided = true, cutout = false, blend = false;
};
struct Corner { V3 p, n; float u = 0, v = 0; uint32_t colour = 0xffffffff; };  // colour: rgba bytes, linear light
struct Triangle { Corner c[3]; int material = 0; };

struct Model {
  std::vector<Triangle> triangles;
  std::vector<Material> materials;
  std::vector<Pixels> textures;
  bool zUp = false;
  Pixels own;  // a picture the file carries itself (a slicer's, Blender's): used as it is
  bool shapes = false;  // asked for by the reader's caller: the shapes, also where the file carries a picture of them
};

constexpr size_t MOST_TRIANGLES = 6'000'000;

// Any of the formats below, by what the bytes say of themselves.
bool readModel(const uint8_t* d, size_t n, Model& m);
bool readStl(const uint8_t* d, size_t n, Model& m);
bool readObj(const uint8_t* d, size_t n, Model& m);
bool readPly(const uint8_t* d, size_t n, Model& m);
bool readOff(const uint8_t* d, size_t n, Model& m);
bool readGlb(const uint8_t* d, size_t n, Model& m);
bool readFbx(const uint8_t* d, size_t n, Model& m);
bool read3mf(const uint8_t* d, size_t n, Model& m);
bool readBlend(const uint8_t* d, size_t n, Model& m);
bool readGcode(const uint8_t* d, size_t n, Model& m);
bool inflate(const uint8_t* d, size_t n, std::vector<uint8_t>& out, size_t most);

inline void face(Model& m, V3 a, V3 b, V3 c, int material = 0, uint32_t ca = 0xffffffff, uint32_t cb = 0xffffffff, uint32_t cc = 0xffffffff) {
  if (!finite3(a) || !finite3(b) || !finite3(c)) return;
  V3 n = unit(cross(b - a, c - a));
  Triangle t; t.material = material;
  t.c[0] = {a, n, 0, 0, ca}; t.c[1] = {b, n, 0, 0, cb}; t.c[2] = {c, n, 0, 0, cc};
  m.triangles.push_back(t);
}
inline uint32_t pack(float r, float g, float b, float a) {
  auto q = [](float x) { return (uint32_t)(std::min(1.f, std::max(0.f, std::isfinite(x) ? x : 0.f)) * 255.f + 0.5f); };
  return q(r) | q(g) << 8 | q(b) << 16 | q(a) << 24;
}
inline float linear(float s) { return s <= 0.04045f ? s / 12.92f : std::pow((s + 0.055f) / 1.055f, 2.4f); }

// Text, word by word, without going past its end.
struct Words {
  const char *p, *end;
  bool line() { while (p < end && *p != '\n') p++; if (p < end) p++; return p < end; }
  void gap() { while (p < end && (*p == ' ' || *p == '\t' || *p == '\r')) p++; }
  void space() { while (p < end && (unsigned char)*p <= ' ') p++; }
  bool atEnd() const { return p >= end; }
  bool number(double& out);
  std::string word() { gap(); const char* s = p; while (p < end && (unsigned char)*p > ' ') p++; return std::string(s, p); }
};
