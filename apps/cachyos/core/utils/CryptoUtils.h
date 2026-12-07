#pragma once

#include <cstdint>
#include <optional>
#include <string>
#include <string_view>
#include <vector>

namespace classflow {

std::string sha256Hex(std::string_view data);
std::string sha256HexBytes(const std::vector<uint8_t>& data);
std::vector<uint8_t> hmacSha256(std::string_view key, std::string_view data);
std::vector<uint8_t> hmacSha256Bytes(const std::vector<uint8_t>& key, std::string_view data);
std::string bytesToHexLower(const std::vector<uint8_t>& bytes);

std::string base64Encode(std::string_view data);
std::string base64EncodeBytes(const std::vector<uint8_t>& data);
std::optional<std::vector<uint8_t>> base64Decode(std::string_view encoded);

} // namespace classflow
