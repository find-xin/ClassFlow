#pragma once

#include <QVariantList>
#include <QVariantMap>
#include <set>
#include <vector>

namespace classflow::detail {

inline QString strVal(const QVariantMap& m, const char* k, const QString& def = {}) {
    auto it = m.constFind(QLatin1String(k));
    return (it != m.constEnd() && it->isValid() && !it->isNull()) ? it->toString() : def;
}

inline int intVal(const QVariantMap& m, const char* k, int def = 0) {
    auto it = m.constFind(QLatin1String(k));
    if (it == m.constEnd() || !it->isValid() || it->isNull()) return def;
    bool ok = false;
    int v = it->toInt(&ok);
    return ok ? v : def;
}

inline double dblVal(const QVariantMap& m, const char* k, double def = 0.0) {
    auto it = m.constFind(QLatin1String(k));
    if (it == m.constEnd() || !it->isValid() || it->isNull()) return def;
    bool ok = false;
    double v = it->toDouble(&ok);
    return ok ? v : def;
}

inline bool boolVal(const QVariantMap& m, const char* k, bool def = false) {
    auto it = m.constFind(QLatin1String(k));
    return (it != m.constEnd() && it->isValid() && !it->isNull()) ? it->toBool() : def;
}

inline std::set<int> variantListToIntSet(const QVariantList& list) {
    std::set<int> out;
    for (const auto& v : list) out.insert(v.toInt());
    return out;
}

inline std::vector<int> variantListToIntVector(const QVariantList& list) {
    std::vector<int> out;
    out.reserve(static_cast<size_t>(list.size()));
    for (const auto& v : list) out.push_back(v.toInt());
    return out;
}

inline QVariantList intVectorToVariantList(const std::vector<int>& vec) {
    QVariantList out;
    out.reserve(static_cast<qsizetype>(vec.size()));
    for (int v : vec) out.push_back(v);
    return out;
}

inline QVariantList intSetToVariantList(const std::set<int>& s) {
    QVariantList out;
    out.reserve(static_cast<qsizetype>(s.size()));
    for (int v : s) out.push_back(v);
    return out;
}

} // namespace classflow::detail
