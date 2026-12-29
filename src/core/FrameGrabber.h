#pragma once

#include <QImage>
#include <QList>
#include <QString>
#include <memory>

namespace FrameGrabber {
bool grab(const QString &videoPath, const QString &jpegPath, quint32 seed, int width = 480);
bool grabAt(const QString &videoPath, const QString &jpegPath, double seconds, int width = 400);
QList<QImage> samples(const QString &videoPath, int count);

// Keeps the film open between pictures.
class Reader {
public:
    explicit Reader(const QString &videoPath);
    ~Reader();
    Q_DISABLE_COPY_MOVE(Reader)
    // The key picture before it. The same one comes back as the same image.
    QImage at(double seconds, int width);

private:
    struct Private;
    std::unique_ptr<Private> d;
    bool m_open = false;
};
} // namespace FrameGrabber
