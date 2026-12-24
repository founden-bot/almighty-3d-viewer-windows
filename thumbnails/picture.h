// A picture of a 3D file, for File Explorer: read from the file's bytes alone and drawn in plain code, without a graphics card,
// so it works in the small isolated process Windows runs thumbnail handlers in. Every number read from a file is checked before
// it is used: the files come from anywhere.
#pragma once
#include <cstddef>
#include <cstdint>
#include <vector>

struct Picture {
  int width = 0, height = 0;
  std::vector<uint8_t> rgba;  // straight alpha, rows from the top
};

// Given by the system the code runs on (Windows Imaging in handler.cpp; the test on a Mac has its own): a PNG or JPEG.
bool decodeImage(const uint8_t* data, size_t size, Picture& out);

// The model's picture, size x size, on nothing. False when the file is not one of the formats, is damaged, or needs another
// program (a GLB with Draco compression): Explorer then shows the app's icon.
bool drawModel(const uint8_t* data, size_t size, int side, Picture& out);
