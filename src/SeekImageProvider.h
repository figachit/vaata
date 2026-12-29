#pragma once

#include "core/SeekFrames.h"

#include <QPointer>
#include <QQuickImageProvider>

class SeekImageProvider : public QQuickImageProvider {
public:
    explicit SeekImageProvider(SeekFrames *frames)
        : QQuickImageProvider(Image)
        , m_frames(frames)
    {
    }
    QImage requestImage(const QString &, QSize *size, const QSize &) override
    {
        const QImage image = m_frames ? m_frames->image() : QImage();
        *size = image.size();
        return image;
    }

private:
    QPointer<SeekFrames> m_frames;
};
