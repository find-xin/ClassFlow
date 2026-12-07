#include "core/utils/Uuid.h"

#include <array>
#include <cctype>
#include <cstdio>
#include <random>

namespace classflow {

std::string toLowerAscii(std::string_view s) {
    std::string out(s);
    for (char& ch : out) {
        ch = static_cast<char>(std::tolower(static_cast<unsigned char>(ch)));
    }
    return out;
}

std::string toUpperAscii(std::string_view s) {
    std::string out(s);
    for (char& ch : out) {
        ch = static_cast<char>(std::toupper(static_cast<unsigned char>(ch)));
    }
    return out;
}

std::string trimAscii(std::string_view s) {
    size_t start = 0;
    while (start < s.size() && std::isspace(static_cast<unsigned char>(s[start]))) {
        ++start;
    }
    size_t end = s.size();
    while (end > start && std::isspace(static_cast<unsigned char>(s[end - 1]))) {
        --end;
    }
    return std::string(s.substr(start, end - start));
}

bool equalsIgnoreCase(std::string_view a, std::string_view b) {
    if (a.size() != b.size()) return false;
    for (size_t i = 0; i < a.size(); ++i) {
        if (std::tolower(static_cast<unsigned char>(a[i])) !=
            std::tolower(static_cast<unsigned char>(b[i]))) {
            return false;
        }
    }
    return true;
}

static bool isHexChar(char c) {
    return std::isxdigit(static_cast<unsigned char>(c)) != 0;
}

bool isValidUuid(std::string_view s) {
    if (s.size() != 36) return false;
    for (size_t i = 0; i < 36; ++i) {
        if (i == 8 || i == 13 || i == 18 || i == 23) {
            if (s[i] != '-') return false;
        } else if (!isHexChar(s[i])) {
            return false;
        }
    }
    return true;
}

std::string generateUuid() {
    static thread_local std::mt19937_64 rng([] {
        std::random_device rd;
        std::seed_seq seq{rd(), rd(), rd(), rd()};
        return std::mt19937_64(seq);
    }());
    std::uniform_int_distribution<uint64_t> dist;
    uint64_t a = dist(rng);
    uint64_t b = dist(rng);

    std::array<uint8_t, 16> bytes{};
    for (int i = 0; i < 8; ++i) {
        bytes[i] = static_cast<uint8_t>((a >> (56 - i * 8)) & 0xFF);
        bytes[8 + i] = static_cast<uint8_t>((b >> (56 - i * 8)) & 0xFF);
    }
    bytes[6] = static_cast<uint8_t>((bytes[6] & 0x0F) | 0x40);
    bytes[8] = static_cast<uint8_t>((bytes[8] & 0x3F) | 0x80);

    char buf[37];
    std::snprintf(
        buf, sizeof(buf),
        "%02x%02x%02x%02x-%02x%02x-%02x%02x-%02x%02x-%02x%02x%02x%02x%02x%02x",
        bytes[0], bytes[1], bytes[2], bytes[3],
        bytes[4], bytes[5], bytes[6], bytes[7],
        bytes[8], bytes[9], bytes[10], bytes[11],
        bytes[12], bytes[13], bytes[14], bytes[15]);
    return std::string(buf);
}

std::string parseOrDeriveUuid(std::string_view s) {
    if (isValidUuid(s)) {
        return std::string(s);
    }
    std::array<uint8_t, 16> hash{};
    for (size_t idx = 0; idx < s.size(); ++idx) {
        uint8_t byte = static_cast<uint8_t>(s[idx]);
        hash[idx % 16] ^= byte;
        size_t pos = (idx * 7 + 3) % 16;
        hash[pos] = static_cast<uint8_t>(hash[pos] + byte);
    }
    hash[6] = static_cast<uint8_t>((hash[6] & 0x0F) | 0x40);
    hash[8] = static_cast<uint8_t>((hash[8] & 0x3F) | 0x80);

    char buf[37];
    std::snprintf(
        buf, sizeof(buf),
        "%02x%02x%02x%02x-%02x%02x-%02x%02x-%02x%02x-%02x%02x%02x%02x%02x%02x",
        hash[0], hash[1], hash[2], hash[3],
        hash[4], hash[5], hash[6], hash[7],
        hash[8], hash[9], hash[10], hash[11],
        hash[12], hash[13], hash[14], hash[15]);
    return std::string(buf);
}

std::string uuidFromSha256Hex(std::string_view hex) {
    if (hex.size() < 32) return generateUuid();
    std::string out;
    out.reserve(36);
    out.append(hex.substr(0, 8));
    out.push_back('-');
    out.append(hex.substr(8, 4));
    out.push_back('-');
    out.append(hex.substr(12, 4));
    out.push_back('-');
    out.append(hex.substr(16, 4));
    out.push_back('-');
    out.append(hex.substr(20, 12));
    return toLowerAscii(out);
}

} // namespace classflow
