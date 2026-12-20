#include "ArtImageProvider.h"

#include "core/Library.h"

#include <QImageReader>
#include <QThreadPool>

namespace {

class ArtResponse : public QQuickImageResponse {
public:
    QQuickTextureFactory *textureFactory() const override { return QQuickTextureFactory::textureFactoryForImage(m_image); }
    QString errorString() const override { return m_error; }

    // Runs on a pool thread. The engine deletes the response only after finished(), so it is alive here.
    void decode(const QString &path, const QSize &requested)
    {
        QImageReader reader(path);
        reader.setAutoTransform(true);
        const QSize full = reader.size();
        // Fit inside what was asked (a 0 side follows the other), never larger than the file.
        if (full.isValid() && (requested.width() > 0 || requested.height() > 0)) {
            QSize want = full.scaled(requested.width() > 0 ? requested.width() : full.width() * 100,
                                     requested.height() > 0 ? requested.height() : full.height() * 100, Qt::KeepAspectRatio);
            if (want.width() < full.width())
                reader.setScaledSize(want);
        }
        m_image = reader.read();
        if (m_image.isNull())
            m_error = reader.errorString();
        emit finished();
    }

    void fail()
    {
        m_error = QStringLiteral("unavailable");
        emit finished();
    }

private:
    QImage m_image;
    QString m_error;
};

} // namespace

ArtImageProvider::ArtImageProvider(Library *library)
    : m_library(library)
{
}

QQuickImageResponse *ArtImageProvider::requestImageResponse(const QString &id, const QSize &requestedSize)
{
    auto *response = new ArtResponse;
    Library *library = m_library.data();
    if (!library) {
        response->fail();
        return response;
    }
    // Called on Qt's image loader thread: the download and the database write happen on the library's thread.
    QMetaObject::invokeMethod(library, [library, id, requestedSize, response]() {
        library->fetchArt(id, true, [response, requestedSize](const QString &local) {
            if (local.isEmpty())
                response->fail();
            else
                QThreadPool::globalInstance()->start(
                    [response, local, requestedSize]() { response->decode(local, requestedSize); });
        });
    });
    return response;
}
