#include "MpvNode.h"
#include "core/DiscInfo.h"

#include <QCoreApplication>
#include <QLocale>

#include <QJSValue>
#include <QVariantList>
#include <QVariantMap>
#include <cmath>
#include <cstring>

namespace MpvNode {

QVariant toVariant(const mpv_node *node)
{
    switch (node->format) {
    case MPV_FORMAT_STRING: return QString::fromUtf8(node->u.string);
    case MPV_FORMAT_FLAG: return bool(node->u.flag);
    case MPV_FORMAT_INT64: return qlonglong(node->u.int64);
    case MPV_FORMAT_DOUBLE: return node->u.double_;
    case MPV_FORMAT_NODE_ARRAY: {
        QVariantList list;
        const mpv_node_list *l = node->u.list;
        for (int i = 0; i < l->num; ++i)
            list.append(toVariant(&l->values[i]));
        return list;
    }
    case MPV_FORMAT_NODE_MAP: {
        QVariantMap map;
        const mpv_node_list *l = node->u.list;
        for (int i = 0; i < l->num; ++i)
            map.insert(QString::fromUtf8(l->keys[i]), toVariant(&l->values[i]));
        return map;
    }
    default: return {};
    }
}

Builder::Builder(const QVariant &v)
{
    set(&m_node, v);
}

Builder::~Builder()
{
    free(&m_node);
}

static char *dupString(const QVariant &v)
{
    const QByteArray b = v.toString().toUtf8();
    char *s = new char[b.size() + 1];
    std::memcpy(s, b.constData(), b.size() + 1);
    return s;
}

void Builder::set(mpv_node *dst, const QVariant &src)
{
    // A JavaScript array arrives wrapped, not as a QVariantList.
    if (src.metaType() == QMetaType::fromType<QJSValue>()) {
        set(dst, src.value<QJSValue>().toVariant());
        return;
    }
    switch (src.typeId()) {
    case QMetaType::QString:
        dst->format = MPV_FORMAT_STRING;
        dst->u.string = dupString(src);
        break;
    case QMetaType::Bool:
        dst->format = MPV_FORMAT_FLAG;
        dst->u.flag = src.toBool() ? 1 : 0;
        break;
    case QMetaType::Int:
    case QMetaType::LongLong:
    case QMetaType::UInt:
    case QMetaType::ULongLong:
        dst->format = MPV_FORMAT_INT64;
        dst->u.int64 = src.toLongLong();
        break;
    case QMetaType::Double:
    case QMetaType::Float: {
        // QML numbers are doubles, which integer properties (sid, chapter) reject.
        const double d = src.toDouble();
        if (d == std::floor(d) && std::abs(d) < 1e15) {
            dst->format = MPV_FORMAT_INT64;
            dst->u.int64 = int64_t(d);
        } else {
            dst->format = MPV_FORMAT_DOUBLE;
            dst->u.double_ = d;
        }
        break;
    }
    case QMetaType::QVariantList:
    case QMetaType::QStringList: {
        const QVariantList list = src.toList();
        dst->format = MPV_FORMAT_NODE_ARRAY;
        auto *l = new mpv_node_list{};
        l->num = int(list.size());
        l->values = new mpv_node[list.size()];
        l->keys = nullptr;
        for (int i = 0; i < list.size(); ++i)
            set(&l->values[i], list[i]);
        dst->u.list = l;
        break;
    }
    case QMetaType::QVariantMap: {
        const QVariantMap map = src.toMap();
        dst->format = MPV_FORMAT_NODE_MAP;
        auto *l = new mpv_node_list{};
        l->num = int(map.size());
        l->values = new mpv_node[map.size()];
        l->keys = new char *[map.size()];
        int i = 0;
        for (auto it = map.cbegin(); it != map.cend(); ++it, ++i) {
            l->keys[i] = dupString(it.key());
            set(&l->values[i], it.value());
        }
        dst->u.list = l;
        break;
    }
    default:
        if (src.canConvert<QString>()) {
            dst->format = MPV_FORMAT_STRING;
            dst->u.string = dupString(src);
        } else {
            dst->format = MPV_FORMAT_NONE;
        }
    }
}

void Builder::free(mpv_node *dst)
{
    switch (dst->format) {
    case MPV_FORMAT_STRING: delete[] dst->u.string; break;
    case MPV_FORMAT_NODE_ARRAY:
    case MPV_FORMAT_NODE_MAP: {
        mpv_node_list *l = dst->u.list;
        for (int i = 0; i < l->num; ++i) {
            if (l->keys)
                delete[] l->keys[i];
            free(&l->values[i]); // NOLINT(clang-analyzer-unix.Malloc): each element once; the analyzer can't tell them apart
        }
        delete[] l->keys;
        delete[] l->values; // NOLINT(clang-analyzer-unix.Malloc): see above
        delete l;
        break;
    }
    default: break;
    }
    dst->format = MPV_FORMAT_NONE;
}

QString languageName(const QString &code)
{
    if (code.isEmpty())
        return {};
    const QString base = code.section(u'-', 0, 0).section(u'_', 0, 0);
    const QLocale::Language lang = QLocale::codeToLanguage(base, QLocale::AnyLanguageCode);
    if (lang == QLocale::AnyLanguage || lang == QLocale::C)
        return code;
    return QLocale::languageToString(lang);
}

QString trackName(const QString &lang, const QString &title)
{
    QString name = lang.isEmpty() ? QCoreApplication::translate("MpvItem", "Unknown") : languageName(lang);
    const QString t = title.trimmed();
    if (t.isEmpty() || t.compare(name, Qt::CaseInsensitive) == 0 || t.compare(lang, Qt::CaseInsensitive) == 0)
        return name;
    return name + QStringLiteral(" \u2013 ") + t;
}

bool videoDropped(const QVariantList &tracks)
{
    bool video = false;
    for (const QVariant &v : tracks) {
        const QVariantMap t = v.toMap();
        if (t.value("type").toString() != QLatin1String("video") || t.value("image").toBool() || t.value("albumart").toBool())
            continue;
        if (t.value("selected").toBool())
            return false;
        video = true;
    }
    return video;
}

namespace {
void set(mpv_handle *mpv, const char *name, const QVariant &value)
{
    Builder b(value);
    mpv_set_property_async(mpv, 0, name, MPV_FORMAT_NODE, b.node());
}

bool fromTheWeb(const QString &url)
{
    return url.startsWith(QLatin1String("http://")) || url.startsWith(QLatin1String("https://"));
}
} // namespace

void load(mpv_handle *mpv, const QString &url, double start, const DiscInfo::SideFiles &beside)
{
    set(mpv, "start", start > 1 ? QStringLiteral("%1").arg(start, 0, 'f', 2) : QStringLiteral("none"));
    set(mpv, "access-references", DiscInfo::mayOpenLinks(url));
    if (!fromTheWeb(url)) { // a trailer brings its own
        // Found by mpv itself they keep their language, so only step in for a fake one.
        for (const char *search : {"sub-auto", "audio-file-auto"})
            set(mpv, search, beside.refused ? QStringLiteral("no") : QStringLiteral("fuzzy"));
        set(mpv, "sub-files", beside.refused ? beside.subtitles : QStringList());
        set(mpv, "audio-files", beside.refused ? beside.audio : QStringList());
    }
    command(mpv, {"loadfile", url, "replace"});
}

void command(mpv_handle *mpv, const QVariantList &args)
{
    // The film itself is open by now.
    if (args.value(0) == QLatin1String("sub-add") && !fromTheWeb(args.value(1).toString()))
        set(mpv, "access-references", false);
    Builder b(args);
    mpv_command_node_async(mpv, 0, b.node());
}

DiscInfo::SideKinds sideKinds(mpv_handle *mpv)
{
    const auto list = [mpv](const char *name) {
        mpv_node node;
        if (mpv_get_property(mpv, name, MPV_FORMAT_NODE, &node) < 0)
            return QStringList();
        const QStringList out = toVariant(&node).toStringList();
        mpv_free_node_contents(&node);
        return out;
    };
    return {list("sub-file-paths"), list("sub-auto-exts"), list("audio-file-auto-exts")};
}

} // namespace MpvNode
