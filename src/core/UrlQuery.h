#pragma once

#include <QUrl>
#include <QUrlQuery>

// QUrlQuery leaves "+", which a server reads as a space ("Romeo + Juliet").
inline void setExactQuery(QUrl &url, const QUrlQuery &query)
{
    url.setQuery(query.query(QUrl::FullyEncoded).replace(u'+', QLatin1String("%2B")));
}
