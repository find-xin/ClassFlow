#include "core/utils/CryptoUtils.h"

#include <openssl/evp.h>
#include <openssl/hmac.h>

#include <array>
#include <cstdio>
#include <stdexcept>

namespace classflow {

std::string bytesToHexLower(const std::vector<uint8_t>& bytes) {
    static constexpr char kHex[] = "0123456789abcdef";
    std::string out;
    out.reserve(bytes.size() * 2);
    for (uint8_t b : bytes) {
        out.push_back(kHex[(b >> 4) & 0x0F]);
        out.push_back(kHex[b & 0x0F]);
    }
    return out;
}

std::string sha256Hex(std::string_view data) {
    EVP_MD_CTX* ctx = EVP_MD_CTX_new();
    if (!ctx) throw std::runtime_error("EVP_MD_CTX_new failed");
    std::array<uint8_t, EVP_MAX_MD_SIZE> digest{};
    unsigned int len = 0;
    bool ok = EVP_DigestInit_ex(ctx, EVP_sha256(), nullptr) == 1 &&
              EVP_DigestUpdate(ctx, data.data(), data.size()) == 1 &&
              EVP_DigestFinal_ex(ctx, digest.data(), &len) == 1;
    EVP_MD_CTX_free(ctx);
    if (!ok) throw std::runtime_error("SHA-256 digest failed");
    return bytesToHexLower(std::vector<uint8_t>(digest.begin(), digest.begin() + len));
}

std::string sha256HexBytes(const std::vector<uint8_t>& data) {
    return sha256Hex(std::string_view(reinterpret_cast<const char*>(data.data()), data.size()));
}

std::vector<uint8_t> hmacSha256(std::string_view key, std::string_view data) {
    std::array<uint8_t, EVP_MAX_MD_SIZE> out{};
    unsigned int len = 0;
    unsigned char* res = HMAC(
        EVP_sha256(),
        key.data(), static_cast<int>(key.size()),
        reinterpret_cast<const unsigned char*>(data.data()), data.size(),
        out.data(), &len);
    if (!res) throw std::runtime_error("HMAC-SHA256 failed");
    return std::vector<uint8_t>(out.begin(), out.begin() + len);
}

std::vector<uint8_t> hmacSha256Bytes(const std::vector<uint8_t>& key, std::string_view data) {
    return hmacSha256(std::string_view(reinterpret_cast<const char*>(key.data()), key.size()), data);
}

std::string base64Encode(std::string_view data) {
    if (data.empty()) return "";
    size_t outLen = 4 * ((data.size() + 2) / 3);
    std::string out(outLen, '\0');
    int written = EVP_EncodeBlock(
        reinterpret_cast<unsigned char*>(out.data()),
        reinterpret_cast<const unsigned char*>(data.data()),
        static_cast<int>(data.size()));
    if (written < 0) return "";
    out.resize(static_cast<size_t>(written));
    return out;
}

std::string base64EncodeBytes(const std::vector<uint8_t>& data) {
    return base64Encode(std::string_view(reinterpret_cast<const char*>(data.data()), data.size()));
}

std::optional<std::vector<uint8_t>> base64Decode(std::string_view encoded) {
    std::string clean;
    clean.reserve(encoded.size());
    for (char c : encoded) {
        if (c != '\r' && c != '\n' && c != ' ' && c != '\t') {
            clean.push_back(c);
        }
    }
    if (clean.empty()) return std::vector<uint8_t>{};
    if (clean.size() % 4 != 0) return std::nullopt;

    // Validate base64 alphabet strictly
    size_t pad = 0;
    for (size_t i = 0; i < clean.size(); ++i) {
        char c = clean[i];
        if (c == '=') {
            if (i < clean.size() - 2) return std::nullopt;
            ++pad;
        } else {
            if (pad > 0) return std::nullopt;
            bool valid = (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') ||
                         (c >= '0' && c <= '9') || c == '+' || c == '/';
            if (!valid) return std::nullopt;
        }
    }

    std::vector<uint8_t> out((clean.size() / 4) * 3);
    int decodedLen = EVP_DecodeBlock(
        out.data(),
        reinterpret_cast<const unsigned char*>(clean.data()),
        static_cast<int>(clean.size()));
    if (decodedLen < 0) return std::nullopt;
    size_t finalLen = static_cast<size_t>(decodedLen);
    if (pad > 0 && finalLen >= pad) {
        finalLen -= pad;
    }
    out.resize(finalLen);
    return out;
}

} // namespace classflow
