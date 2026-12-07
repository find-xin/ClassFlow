#pragma once

#include <nlohmann/json.hpp>
#include <optional>
#include <set>
#include <string>
#include <vector>

namespace classflow::json_util {

inline std::optional<std::string> optString(const nlohmann::json& j, const char* key) {
    auto it = j.find(key);
    if (it == j.end() || it->is_null()) return std::nullopt;
    if (it->is_string()) return it->get<std::string>();
    return std::nullopt;
}

inline std::string getString(const nlohmann::json& j, const char* key, const std::string& def = "") {
    return optString(j, key).value_or(def);
}

inline std::optional<int> optInt(const nlohmann::json& j, const char* key) {
    auto it = j.find(key);
    if (it == j.end() || it->is_null()) return std::nullopt;
    if (it->is_number_integer()) return it->get<int>();
    if (it->is_number_float()) return static_cast<int>(it->get<double>());
    return std::nullopt;
}

inline int getInt(const nlohmann::json& j, const char* key, int def = 0) {
    return optInt(j, key).value_or(def);
}

inline std::optional<double> optDouble(const nlohmann::json& j, const char* key) {
    auto it = j.find(key);
    if (it == j.end() || it->is_null()) return std::nullopt;
    if (it->is_number()) return it->get<double>();
    if (it->is_string()) {
        try {
            return std::stod(it->get<std::string>());
        } catch (...) {
            return std::nullopt;
        }
    }
    return std::nullopt;
}

inline double getDouble(const nlohmann::json& j, const char* key, double def = 0.0) {
    return optDouble(j, key).value_or(def);
}

inline std::optional<bool> optBool(const nlohmann::json& j, const char* key) {
    auto it = j.find(key);
    if (it == j.end() || it->is_null()) return std::nullopt;
    if (it->is_boolean()) return it->get<bool>();
    return std::nullopt;
}

inline bool getBool(const nlohmann::json& j, const char* key, bool def = false) {
    return optBool(j, key).value_or(def);
}

inline std::optional<std::set<int>> optIntSet(const nlohmann::json& j, const char* key) {
    auto it = j.find(key);
    if (it == j.end() || it->is_null() || !it->is_array()) return std::nullopt;
    std::set<int> out;
    for (const auto& elem : *it) {
        if (elem.is_number_integer()) out.insert(elem.get<int>());
    }
    return out;
}

inline std::optional<std::vector<int>> optIntVec(const nlohmann::json& j, const char* key) {
    auto it = j.find(key);
    if (it == j.end() || it->is_null() || !it->is_array()) return std::nullopt;
    std::vector<int> out;
    for (const auto& elem : *it) {
        if (elem.is_number_integer()) out.push_back(elem.get<int>());
    }
    return out;
}

inline std::vector<std::string> getStringVec(const nlohmann::json& j, const char* key) {
    auto it = j.find(key);
    if (it == j.end() || it->is_null() || !it->is_array()) return {};
    std::vector<std::string> out;
    for (const auto& elem : *it) {
        if (elem.is_string()) out.push_back(elem.get<std::string>());
    }
    return out;
}

template <typename T>
inline void putOpt(nlohmann::json& j, const char* key, const std::optional<T>& val) {
    if (val.has_value()) {
        j[key] = *val;
    }
}

inline void putIntSetOpt(nlohmann::json& j, const char* key, const std::optional<std::set<int>>& val) {
    if (val.has_value()) {
        j[key] = std::vector<int>(val->begin(), val->end());
    }
}

} // namespace classflow::json_util
