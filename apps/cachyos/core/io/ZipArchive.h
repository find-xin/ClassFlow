#pragma once

#include <cstdint>
#include <map>
#include <string>
#include <vector>

namespace classflow {

class ZipArchive {
public:
    static std::vector<uint8_t> createArchive(const std::map<std::string, std::string>& files);
    static std::map<std::string, std::string> extractArchive(const std::vector<uint8_t>& data);
};

} // namespace classflow
