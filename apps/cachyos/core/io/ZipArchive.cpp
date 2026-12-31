#include "core/io/ZipArchive.h"

#include <array>
#include <cstdint>
#include <stdexcept>
#include <zip.h>

namespace classflow {

namespace {

constexpr zip_uint64_t kMaxEntryBytes = 128ull * 1024ull * 1024ull;
constexpr zip_uint64_t kMaxTotalBytes = 256ull * 1024ull * 1024ull;
constexpr zip_int64_t kMaxEntries = 4096;

uint32_t crc32Of(const std::string& data) {
    static const std::array<uint32_t, 256> table = [] {
        std::array<uint32_t, 256> t{};
        for (uint32_t i = 0; i < 256; ++i) {
            uint32_t c = i;
            for (int k = 0; k < 8; ++k) {
                c = (c & 1u) ? (0xEDB88320u ^ (c >> 1)) : (c >> 1);
            }
            t[i] = c;
        }
        return t;
    }();
    uint32_t crc = 0xFFFFFFFFu;
    for (unsigned char ch : data) {
        crc = table[(crc ^ ch) & 0xFFu] ^ (crc >> 8);
    }
    return ~crc;
}

} // namespace

std::vector<uint8_t> ZipArchive::createArchive(const std::map<std::string, std::string>& files) {
    zip_error_t err;
    zip_error_init(&err);

    zip_source_t* src = zip_source_buffer_create(nullptr, 0, 0, &err);
    if (!src) {
        std::string msg = zip_error_strerror(&err);
        zip_error_fini(&err);
        throw std::runtime_error("zip_source_buffer_create failed: " + msg);
    }
    zip_source_keep(src);

    zip_t* za = zip_open_from_source(src, ZIP_CREATE | ZIP_TRUNCATE, &err);
    if (!za) {
        std::string msg = zip_error_strerror(&err);
        zip_source_free(src);
        zip_error_fini(&err);
        throw std::runtime_error("zip_open_from_source failed: " + msg);
    }

    try {
        for (const auto& [name, content] : files) {
            zip_source_t* entrySrc = zip_source_buffer(za, content.data(), content.size(), 0);
            if (!entrySrc) {
                throw std::runtime_error("zip_source_buffer failed for " + name);
            }
            zip_int64_t idx = zip_file_add(za, name.c_str(), entrySrc, ZIP_FL_OVERWRITE | ZIP_FL_ENC_UTF_8);
            if (idx < 0) {
                zip_source_free(entrySrc);
                throw std::runtime_error("zip_file_add failed for " + name + ": " + zip_strerror(za));
            }
        }
        if (zip_close(za) < 0) {
            std::string msg = zip_strerror(za);
            zip_discard(za);
            zip_source_free(src);
            zip_error_fini(&err);
            throw std::runtime_error("zip_close failed: " + msg);
        }
    } catch (...) {
        zip_discard(za);
        zip_source_free(src);
        zip_error_fini(&err);
        throw;
    }

    if (zip_source_open(src) < 0) {
        std::string msg = zip_error_strerror(zip_source_error(src));
        zip_source_free(src);
        zip_error_fini(&err);
        throw std::runtime_error("zip_source_open failed: " + msg);
    }

    zip_stat_t st;
    zip_stat_init(&st);
    zip_source_stat(src, &st);
    std::vector<uint8_t> result(static_cast<size_t>(st.size));
    size_t offset = 0;
    while (offset < result.size()) {
        zip_int64_t n = zip_source_read(src, result.data() + offset, result.size() - offset);
        if (n <= 0) break;
        offset += static_cast<size_t>(n);
    }
    zip_source_close(src);
    zip_source_free(src);
    zip_error_fini(&err);
    result.resize(offset);
    return result;
}

std::map<std::string, std::string> ZipArchive::extractArchive(const std::vector<uint8_t>& data) {
    if (data.empty()) {
        throw std::runtime_error("Empty ZIP archive");
    }
    zip_error_t err;
    zip_error_init(&err);

    zip_source_t* src = zip_source_buffer_create(data.data(), data.size(), 0, &err);
    if (!src) {
        std::string msg = zip_error_strerror(&err);
        zip_error_fini(&err);
        throw std::runtime_error("zip_source_buffer_create failed: " + msg);
    }

    zip_t* za = zip_open_from_source(src, ZIP_RDONLY, &err);
    if (!za) {
        std::string msg = zip_error_strerror(&err);
        zip_source_free(src);
        zip_error_fini(&err);
        throw std::runtime_error("zip_open_from_source failed: " + msg);
    }

    std::map<std::string, std::string> out;
    zip_int64_t numEntries = zip_get_num_entries(za, 0);
    if (numEntries < 0 || numEntries > kMaxEntries) {
        zip_close(za);
        zip_error_fini(&err);
        throw std::runtime_error("ZIP archive has too many entries");
    }
    zip_uint64_t totalBytes = 0;
    for (zip_int64_t i = 0; i < numEntries; ++i) {
        zip_stat_t st;
        if (zip_stat_index(za, static_cast<zip_uint64_t>(i), 0, &st) != 0) continue;
        std::string name = st.name ? st.name : "";
        if (name.empty() || name.back() == '/') continue;
        if (!(st.valid & ZIP_STAT_SIZE)) {
            zip_close(za);
            zip_error_fini(&err);
            throw std::runtime_error("ZIP entry missing size metadata: " + name);
        }
        if (st.size > kMaxEntryBytes) {
            zip_close(za);
            zip_error_fini(&err);
            throw std::runtime_error("ZIP entry exceeds 128 MB limit: " + name);
        }
        if (totalBytes > kMaxTotalBytes || st.size > kMaxTotalBytes - totalBytes) {
            zip_close(za);
            zip_error_fini(&err);
            throw std::runtime_error("ZIP archive exceeds 256 MB total uncompressed limit");
        }
        if (st.comp_method == ZIP_CM_STORE && st.comp_size != st.size) {
            zip_close(za);
            zip_error_fini(&err);
            throw std::runtime_error("ZIP stored entry has inconsistent sizes: " + name);
        }

        zip_file_t* zf = zip_fopen_index(za, static_cast<zip_uint64_t>(i), 0);
        if (!zf) {
            zip_close(za);
            zip_error_fini(&err);
            throw std::runtime_error("zip_fopen_index failed for " + name);
        }
        std::string content;
        char chunk[65536];
        size_t total = 0;
        while (true) {
            zip_int64_t n = zip_fread(zf, chunk, sizeof(chunk));
            if (n < 0) {
                zip_fclose(zf);
                zip_close(za);
                zip_error_fini(&err);
                throw std::runtime_error("zip_fread failed for " + name);
            }
            if (n == 0) break;
            if (static_cast<size_t>(n) > kMaxEntryBytes - total) {
                zip_fclose(zf);
                zip_close(za);
                zip_error_fini(&err);
                throw std::runtime_error("ZIP entry exceeds 128 MB decompressed limit: " + name);
            }
            if (static_cast<size_t>(n) > kMaxTotalBytes - (totalBytes + total)) {
                zip_fclose(zf);
                zip_close(za);
                zip_error_fini(&err);
                throw std::runtime_error("ZIP archive exceeds 256 MB total decompressed limit");
            }
            content.append(chunk, static_cast<size_t>(n));
            total += static_cast<size_t>(n);
        }
        const int closeResult = zip_fclose(zf);
        if (total != st.size) {
            zip_close(za);
            zip_error_fini(&err);
            throw std::runtime_error("ZIP entry size mismatch: " + name);
        }
        if (closeResult != 0) {
            zip_close(za);
            zip_error_fini(&err);
            throw std::runtime_error("ZIP entry failed integrity verification: " + name);
        }
        if ((st.valid & ZIP_STAT_CRC) && crc32Of(content) != st.crc) {
            zip_close(za);
            zip_error_fini(&err);
            throw std::runtime_error("ZIP entry failed CRC-32 integrity verification: " + name);
        }
        totalBytes += total;
        out[name] = std::move(content);
    }

    zip_close(za);
    zip_error_fini(&err);
    return out;
}

} // namespace classflow
