#include "core/io/ZipArchive.h"

#include <stdexcept>
#include <zip.h>

namespace classflow {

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
    static constexpr zip_uint64_t kMaxEntryBytes = 128ull * 1024ull * 1024ull;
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
    for (zip_int64_t i = 0; i < numEntries; ++i) {
        zip_stat_t st;
        if (zip_stat_index(za, static_cast<zip_uint64_t>(i), 0, &st) != 0) continue;
        std::string name = st.name ? st.name : "";
        if (name.empty() || name.back() == '/') continue;
        if (st.size > kMaxEntryBytes) {
            zip_close(za);
            zip_error_fini(&err);
            throw std::runtime_error("ZIP entry exceeds 128 MB limit: " + name);
        }

        zip_file_t* zf = zip_fopen_index(za, static_cast<zip_uint64_t>(i), 0);
        if (!zf) {
            zip_close(za);
            zip_error_fini(&err);
            throw std::runtime_error("zip_fopen_index failed for " + name);
        }
        std::string content(static_cast<size_t>(st.size), '\0');
        size_t total = 0;
        while (total < content.size()) {
            zip_int64_t n = zip_fread(zf, content.data() + total, content.size() - total);
            if (n < 0) {
                zip_fclose(zf);
                zip_close(za);
                zip_error_fini(&err);
                throw std::runtime_error("zip_fread failed for " + name);
            }
            if (n == 0) break;
            total += static_cast<size_t>(n);
        }
        content.resize(total);
        zip_fclose(zf);
        out[name] = std::move(content);
    }

    zip_close(za);
    zip_error_fini(&err);
    return out;
}

} // namespace classflow
