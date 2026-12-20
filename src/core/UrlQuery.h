#pragma once

#include <QUrl>
#include <QUrlQuery>

// Sets the query so a server reads each value as given: QUrlQuery leaves "+" as it is, and a server takes it for a space
// ("Romeo + Juliet" would be searched as "Romeo   Juliet").
inline void setExactQuery(QUrl &url, const QUrlQuery &query)
{
    url.setQuery(query.query(QUrl::FullyEncoded).replace(u'+', QLatin1String("%2B")));
}
