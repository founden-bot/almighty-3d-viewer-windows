// JSON as glTF uses it, read once into a tree. Depth and size are bounded by the text itself.
#pragma once
#include <cstdlib>
#include <cstring>
#include <memory>
#include <string>
#include <utility>
#include <vector>

struct Json {
  enum Kind { None, Bool, Number, Text, List, Map } kind = None;
  double number = 0; std::string text; std::vector<Json> list; std::vector<std::pair<std::string, Json>> map;
  static const Json& nothing() { static const Json n; return n; }
  const Json& operator[](const char* k) const { if (kind == Map) for (auto& e : map) if (e.first == k) return e.second; return nothing(); }
  const Json& operator[](size_t i) const { return kind == List && i < list.size() ? list[i] : nothing(); }
  const Json& operator[](int i) const { return i < 0 ? nothing() : (*this)[(size_t)i]; }
  explicit operator bool() const { return kind != None; }
  size_t size() const { return kind == List ? list.size() : 0; }
  double or_(double d) const { return kind == Number ? number : d; }
  bool yes() const { return kind == Bool && number != 0; }
  // A place in a list, or -1.
  int at() const { return kind == Number && number >= 0 && number < 1e9 ? (int)number : -1; }
};

class JsonReader {
  const char *p, *end;
  void space() { while (p < end && (*p == ' ' || *p == '\t' || *p == '\n' || *p == '\r')) p++; }
  bool word(const char* w) { size_t l = std::strlen(w); if ((size_t)(end - p) < l || std::memcmp(p, w, l)) return false; p += l; return true; }
  bool text(std::string& out) {
    if (p >= end || *p != '"') return false;
    for (p++; p < end && *p != '"'; p++) {
      if (*p != '\\') { out += *p; continue; }
      if (++p >= end) return false;
      switch (*p) {
        case 'n': out += '\n'; break; case 't': out += '\t'; break; case 'r': out += '\r'; break; case 'b': case 'f': break;
        case 'u': if (end - p < 5) return false; out += '?'; p += 4; break;  // names are only compared with plain letters
        default: out += *p;
      }
    }
    if (p >= end) return false;
    p++; return true;
  }
 public:
  JsonReader(const char* s, size_t n) : p(s), end(s + n) {}
  bool value(Json& v, int depth = 0) {
    if (depth > 64) return false;
    space(); if (p >= end) return false;
    if (*p == '{') {
      v.kind = Json::Map; p++; space(); if (p < end && *p == '}') { p++; return true; }
      while (true) {
        space(); std::string k; if (!text(k)) return false; space(); if (p >= end || *p++ != ':') return false;
        v.map.emplace_back(std::move(k), Json{}); if (!value(v.map.back().second, depth + 1)) return false;
        space(); if (p >= end) return false; if (*p == ',') { p++; continue; } if (*p++ == '}') return true; return false;
      }
    }
    if (*p == '[') {
      v.kind = Json::List; p++; space(); if (p < end && *p == ']') { p++; return true; }
      while (true) {
        v.list.emplace_back(); if (!value(v.list.back(), depth + 1)) return false;
        space(); if (p >= end) return false; if (*p == ',') { p++; continue; } if (*p++ == ']') return true; return false;
      }
    }
    if (*p == '"') { v.kind = Json::Text; return text(v.text); }
    if (word("true")) { v.kind = Json::Bool; v.number = 1; return true; }
    if (word("false")) { v.kind = Json::Bool; return true; }
    if (word("null")) return true;
    char b[64]; size_t l = 0; while (p < end && l < 63 && (std::strchr("+-.eE", *p) || (*p >= '0' && *p <= '9'))) b[l++] = *p++;
    b[l] = 0; if (!l) return false; v.kind = Json::Number; v.number = std::strtod(b, nullptr); return true;
  }
};
