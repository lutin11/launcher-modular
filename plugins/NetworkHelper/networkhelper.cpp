#include "networkhelper.h"
#include <QAuthenticator>
#include <QNetworkRequest>
#include <QNetworkReply>
#include <QXmlStreamReader>
#include <QUrl>
#include <QDebug>
#include <QTimer>
#include <QUrl>
#include <QObject>

namespace {
// Responses are buffered in memory before being handed over to QML. A
// malicious or compromised server must not be able to exhaust the launcher's
// memory with an endless body.
const qint64 kMaxResponseBytes = 8 * 1024 * 1024;

// A stalled or half-open connection (sleeping client, dropped NAT state)
// would otherwise keep a reply pending forever: QML "loading" states only
// end when requestFinished arrives, and a finished-less reply emits nothing.
// Aborting still runs the finished handler, which reports the request like a
// network error (status 0), so every caller surfaces an error instead of an
// endless spinner.
const int kRequestTimeoutMs = 30 * 1000;

// Per-request slot for the credentials of a request (see sendRequest). The
// value is the "Authorization: Basic …" header text, kept away from the
// wire: sending it preemptively makes servers that only accept a stronger
// scheme (TVHeadend: Digest) answer 401 to every request, and Qt then mixes
// the manual header with its own authentication cache and gives up on some
// requests without ever trying the offered scheme. With nothing on the wire
// before the challenge, Qt answers it reliably.
const QNetworkRequest::Attribute kCredentialsAttribute =
        static_cast<QNetworkRequest::Attribute>(QNetworkRequest::User + 1);
}

NetworkHelper::NetworkHelper(QObject *parent)
    : QObject(parent),
      manager(new AuthNetworkAccessManager(this)),
      requestManager(new AuthNetworkAccessManager(this)) {
    connect(manager, &QNetworkAccessManager::finished, this, &NetworkHelper::onReplyFinished);
}

AuthNetworkAccessManager::AuthNetworkAccessManager(QObject *parent)
    : QNetworkAccessManager(parent) {
    connect(this, &QNetworkAccessManager::authenticationRequired,
            this, &AuthNetworkAccessManager::applyCredentials);
}

void AuthNetworkAccessManager::applyCredentials(QNetworkReply *reply,
                                                QAuthenticator *authenticator) {
    QByteArray header = reply->request().attribute(kCredentialsAttribute).toByteArray();
    if (header.isEmpty())
        header = reply->request().rawHeader("Authorization");
    if (!header.startsWith("Basic "))
        return;
    const QByteArray credentials = QByteArray::fromBase64(header.mid(6));
    const int separator = credentials.indexOf(':');
    if (separator < 0)
        return;
    authenticator->setUser(QString::fromUtf8(credentials.left(separator)));
    authenticator->setPassword(QString::fromUtf8(credentials.mid(separator + 1)));
}

void NetworkHelper::sendRequest(const QString &tag, const QString &method,
                                const QString &url, const QString &body,
                                const QString &headers) {
    QUrl qurl(url);
    if (!qurl.isValid() || (qurl.scheme() != "http" && qurl.scheme() != "https")) {
        emit requestFinished(tag, 0, QString());
        return;
    }

    QNetworkRequest request(qurl);
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::NoLessSafeRedirectPolicy);
    request.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("launchermodular"));

    const QStringList lines = headers.split(QLatin1Char('\n'));
    for (const QString &line : lines) {
        const int colon = line.indexOf(QLatin1Char(':'));
        if (colon > 0) {
            const QByteArray name = line.left(colon).trimmed().toUtf8();
            const QByteArray value = line.mid(colon + 1).trimmed().toUtf8();
            if (name.compare("authorization", Qt::CaseInsensitive) == 0
                && value.startsWith("Basic ")) {
                // Keep the credentials for applyCredentials instead of
                // sending them: the server answers the anonymous request
                // with its challenge and Qt replies with that scheme.
                request.setAttribute(kCredentialsAttribute, value);
                continue;
            }
            request.setRawHeader(name, value);
        }
    }

    QNetworkReply *reply = requestManager->sendCustomRequest(request, method.toUtf8(), body.toUtf8());
    QTimer *deadline = new QTimer(reply);
    deadline->setSingleShot(true);
    connect(deadline, &QTimer::timeout, reply, [reply]() {
        reply->setProperty("timedOut", true);
        reply->abort();
    });
    deadline->start(kRequestTimeoutMs);
    connect(reply, &QNetworkReply::downloadProgress, reply, [reply](qint64 received, qint64 total) {
        Q_UNUSED(total);
        if (received > kMaxResponseBytes)
            reply->abort();
    });
    connect(reply, &QNetworkReply::finished, this, [this, reply, tag]() {
        const bool canceled = reply->error() == QNetworkReply::OperationCanceledError;
        const int status = canceled ? 0
                                    : reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const QString content = canceled ? QString() : QString::fromUtf8(reply->readAll());
        if (canceled)
            qWarning() << "NetworkHelper: request" << tag
                       << (reply->property("timedOut").toBool() ? "timed out"
                                                                : "exceeded the size limit");
        reply->deleteLater();
        emit requestFinished(tag, status, content);
    });
}

void NetworkHelper::checkUrlReachable(const QString &url) {
    QUrl qurl(url);
    if (!qurl.isValid() || (qurl.scheme() != "http" && qurl.scheme() != "https")) {
        qDebug() << "Invalid URL format :" << url;
        emit urlCheckCompleted(false, false);
        return;
    }

    QNetworkRequest request(qurl);
    // To redirect to https.
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::NoLessSafeRedirectPolicy);
    // Add User-Agent
    request.setHeader(QNetworkRequest::UserAgentHeader,
                       QStringLiteral("Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0 Safari/537.36"));

    manager->get(request);
}

void NetworkHelper::onReplyFinished(QNetworkReply *reply) {
    bool isReachable = (reply->error() == QNetworkReply::NoError);
    bool isRssFeed = false;

    if (isReachable) {
        // Check for RSS-compatible content types
        QString contentType = reply->header(QNetworkRequest::ContentTypeHeader).toString();
        qDebug() << "Content Type:" << contentType;
        QXmlStreamReader xml(reply);
        while (!xml.atEnd() && !xml.hasError()) {
            xml.readNext();
            qDebug() << "RSS readNext";
            if (xml.isStartElement()) {
                qDebug() << "RSS name:" << xml.name();
                if (xml.name() == QLatin1String("rss") ||
                    xml.name() == QLatin1String("feed") ||
                    xml.name() == QLatin1String("channel") ||
                    xml.name() == QLatin1String("RDF")) {
                    isRssFeed = true;
                    break;
                }
            }
        }
    }

    emit urlCheckCompleted(isReachable, isRssFeed);
    reply->deleteLater(); // Clean up the reply object
}

