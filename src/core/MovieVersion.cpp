#include "MovieVersion.h"

#include <array>
#include <tuple>

namespace {
struct Class {
    int overWidth, overHeight;
    const char *name;
};
// The best first. A picture just over the class below belongs to it: cropped bars make it smaller, never larger.
constexpr std::array<Class, 6> kClasses{{
    {5000, 2880, "8K"},
    {2560, 1440, "4K"},
    {1920, 1080, "1440p"},
    {1280, 720, "1080p"},
    {1024, 576, "720p"},
    {1024, 480, "576p"},
}};

// Index in kClasses, its size for anything smaller. A turned video is measured by its long side.
int classOf(int width, int height)
{
    const int w = qMax(width, height), h = qMin(width, height);
    int i = 0;
    for (const Class &c : kClasses) {
        if (w > c.overWidth || h > c.overHeight)
            return i;
        ++i;
    }
    return i;
}

// Bits a second: as the file says, else from its size and length.
double bitrateOf(const QVariantMap &r)
{
    const double said = r.value("bitrate").toDouble(), seconds = r.value("duration").toDouble();
    return said > 0 ? said : seconds > 0 ? r.value("size").toDouble() * 8 / seconds : 0;
}
} // namespace

namespace MovieVersion {

QString quality(int width, int height, bool hdr)
{
    if (width <= 0 || height <= 0)
        return {};
    const auto i = size_t(classOf(width, height));
    const QString name = QString::fromLatin1(i < kClasses.size() ? kClasses.at(i).name : "480p");
    return hdr ? name + QStringLiteral(" HDR") : name;
}

bool better(const QVariantMap &a, const QVariantMap &b)
{
    auto rank = [](const QVariantMap &r) {
        const int w = r.value("video_width").toInt(), h = r.value("video_height").toInt();
        const bool known = r.value("quality_checked").toInt() == 1 && w > 0 && h > 0;
        return std::tuple(known, known ? -classOf(w, h) : 0, known && r.value("hdr").toBool(), known ? bitrateOf(r) : 0.0,
                          r.value("id").toInt());
    };
    return rank(a) > rank(b);
}

} // namespace MovieVersion
