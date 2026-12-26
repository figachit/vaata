#pragma once

#include <QPointer>
#include <QQuickAsyncImageProvider>

class Library;

class ArtImageProvider : public QQuickAsyncImageProvider {
public:
    explicit ArtImageProvider(Library *library);
    QQuickImageResponse *requestImageResponse(const QString &id, const QSize &requestedSize) override;

private:
    QPointer<Library> m_library;
};
