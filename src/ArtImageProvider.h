#pragma once

#include <QPointer>
#include <QQuickAsyncImageProvider>

class Library;

// image://art/<table>/<id>/<column>/<size><tmdbPath>: TMDB artwork, downloaded the first time an Image shows it (ahead of
// the prefetch queue), then decoded off the UI thread at the size the Image asks for.
class ArtImageProvider : public QQuickAsyncImageProvider {
public:
    explicit ArtImageProvider(Library *library);
    QQuickImageResponse *requestImageResponse(const QString &id, const QSize &requestedSize) override;

private:
    QPointer<Library> m_library;
};
