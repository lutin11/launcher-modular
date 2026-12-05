#ifndef NETWORKHELPER_H
#define NETWORKHELPER_H

#include <QObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QObject>

class QAuthenticator;

// QNetworkAccessManager::authenticationRequired is a protected signal: only
// a subclass can subscribe to it. The subclass answers Digest challenges
// with the credentials the request already carries (see applyCredentials).
class AuthNetworkAccessManager : public QNetworkAccessManager {
    Q_OBJECT
public:
    explicit AuthNetworkAccessManager(QObject *parent = nullptr);

    // QML passes credentials as an "Authorization: Basic" header, which
    // browsers would rather turn into a Digest exchange. TVHeadend only
    // accepts HTTP Digest: it answers 401 with a Digest challenge even when
    // a correct Basic header is present. Qt performs that exchange itself
    // as soon as a handler of the signal fills the authenticator, so the
    // Basic header serves as the credential carrier: decode it and hand the
    // user and the password over. Servers that do accept Basic are never
    // challenged and unaffected.
    static void applyCredentials(QNetworkReply *reply, QAuthenticator *authenticator);
};

class NetworkHelper : public QObject {
    Q_OBJECT
public:
    explicit NetworkHelper(QObject *parent = nullptr);

    // QML-callable functions
    Q_INVOKABLE void checkUrlReachable(const QString &url);

    // Sends an arbitrary HTTP request. QML's XMLHttpRequest refuses the REPORT
    // verb used by CalDAV ("Unsupported HTTP method type"), and libcurl-less
    // alternatives do not exist in QML: the network stack of Qt is used here.
    // headers holds "Name: value" lines separated by newlines.
    Q_INVOKABLE void sendRequest(const QString &tag, const QString &method,
                                 const QString &url, const QString &body,
                                 const QString &headers);

signals:
    void urlCheckCompleted(bool reachable, bool isRssFeed);
    void requestFinished(const QString &tag, int status, const QString &body);

private slots:
    void onReplyFinished(QNetworkReply *reply);

private:
    AuthNetworkAccessManager *manager;
    // Separate manager: the finished() handler of the one above is reserved
    // for the RSS checks and consumes the reply body.
    AuthNetworkAccessManager *requestManager;
};

#endif // NETWORKHELPER_H
