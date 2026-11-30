#include "securestore.h"

#include <QByteArray>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QStandardPaths>
#include <QDebug>

#include <openssl/evp.h>
#include <openssl/rand.h>

namespace {
const char *kPrefix = "enc:v1:";

QByteArray randomBytes(int count)
{
    QByteArray bytes(count, 0);
    if (RAND_bytes(reinterpret_cast<unsigned char *>(bytes.data()), count) != 1)
        return QByteArray();
    return bytes;
}
}

SecureStore::SecureStore(QObject *parent)
    : QObject(parent)
{
}

SecureStore::~SecureStore()
{
    OPENSSL_cleanse(m_key.data(), m_key.size());
    m_key.clear();
}

bool SecureStore::keyReady()
{
    return key().size() == 32;
}

QString SecureStore::keyPath() const
{
    QString directory = QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation);
    if (directory.isEmpty())
        directory = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
    if (directory.isEmpty())
        directory = QDir::homePath() + QStringLiteral("/.config/launchermodular.lut11");
    return directory + QStringLiteral("/secure.key");
}

QByteArray SecureStore::key()
{
    if (!m_key.isEmpty())
        return m_key;

    QFile file(keyPath());
    if (file.exists() && file.open(QIODevice::ReadOnly)) {
        m_key = file.readAll();
        file.close();
        if (m_key.size() == 32)
            return m_key;
        m_key.clear();
    }

    const QByteArray generated = randomBytes(32);
    if (generated.size() != 32) {
        qWarning() << "SecureStore: cannot generate the encryption key";
        return QByteArray();
    }

    QDir().mkpath(QFileInfo(file).absolutePath());
    if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        qWarning() << "SecureStore: cannot write" << keyPath();
        // An ephemeral key would encrypt data that becomes undecryptable at
        // the next start: refuse to work instead of pretending success.
        OPENSSL_cleanse(const_cast<char *>(generated.constData()), generated.size());
        return QByteArray();
    }
    file.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner);
    file.write(generated);
    file.close();
    m_key = generated;
    return m_key;
}

QString SecureStore::encrypt(const QString &plainText)
{
    if (plainText.isEmpty())
        return QString();
    if (plainText.startsWith(QString::fromLatin1(kPrefix)))
        return plainText;

    const QByteArray secret = key();
    if (secret.size() != 32)
        return QString(); // never store a secret in plain text

    const QByteArray iv = randomBytes(12);
    if (iv.size() != 12)
        return QString();

    EVP_CIPHER_CTX *ctx = EVP_CIPHER_CTX_new();
    if (!ctx)
        return QString();

    QByteArray cipher(plainText.toUtf8().size() + 16, 0);
    int length = 0;
    int total = 0;
    QByteArray input = plainText.toUtf8();
    bool ok = EVP_EncryptInit_ex(ctx, EVP_aes_256_gcm(), nullptr,
                                 reinterpret_cast<const unsigned char *>(secret.constData()),
                                 reinterpret_cast<const unsigned char *>(iv.constData())) == 1;
    if (ok)
        ok = EVP_EncryptUpdate(ctx, reinterpret_cast<unsigned char *>(cipher.data()), &length,
                               reinterpret_cast<const unsigned char *>(input.constData()),
                               input.size()) == 1;
    if (ok) {
        total = length;
        ok = EVP_EncryptFinal_ex(ctx, reinterpret_cast<unsigned char *>(cipher.data()) + total,
                                 &length) == 1;
        total += length;
    }
    QByteArray tag(16, 0);
    if (ok)
        ok = EVP_CIPHER_CTX_ctrl(ctx, EVP_CTRL_GCM_GET_TAG, tag.size(), tag.data()) == 1;
    EVP_CIPHER_CTX_free(ctx);
    OPENSSL_cleanse(input.data(), input.size());
    if (!ok)
        return QString();

    cipher.resize(total);
    const QByteArray payload = iv + tag + cipher;
    OPENSSL_cleanse(cipher.data(), cipher.size());
    return QString::fromLatin1(kPrefix) + QString::fromLatin1(payload.toBase64());
}

QString SecureStore::decrypt(const QString &storedText)
{
    if (storedText.isEmpty())
        return QString();
    const QString prefix = QString::fromLatin1(kPrefix);
    if (!storedText.startsWith(prefix))
        return storedText; // legacy plain value

    const QByteArray payload = QByteArray::fromBase64(storedText.mid(prefix.size()).toLatin1());
    if (payload.size() < 28)
        return QString();

    const QByteArray secret = key();
    if (secret.size() != 32)
        return QString();

    const QByteArray iv = payload.left(12);
    const QByteArray tag = payload.mid(12, 16);
    const QByteArray cipher = payload.mid(28);

    EVP_CIPHER_CTX *ctx = EVP_CIPHER_CTX_new();
    if (!ctx)
        return QString();

    QByteArray plain(cipher.size() + 16, 0);
    int length = 0;
    int total = 0;
    bool ok = EVP_DecryptInit_ex(ctx, EVP_aes_256_gcm(), nullptr,
                                 reinterpret_cast<const unsigned char *>(secret.constData()),
                                 reinterpret_cast<const unsigned char *>(iv.constData())) == 1;
    if (ok)
        ok = EVP_DecryptUpdate(ctx, reinterpret_cast<unsigned char *>(plain.data()), &length,
                               reinterpret_cast<const unsigned char *>(cipher.constData()),
                               cipher.size()) == 1;
    if (ok) {
        total = length;
        ok = EVP_CIPHER_CTX_ctrl(ctx, EVP_CTRL_GCM_SET_TAG, tag.size(),
                                 const_cast<char *>(tag.constData())) == 1;
    }
    if (ok)
        ok = EVP_DecryptFinal_ex(ctx, reinterpret_cast<unsigned char *>(plain.data()) + total,
                                 &length) == 1;
    if (ok)
        total += length;
    EVP_CIPHER_CTX_free(ctx);
    if (!ok) {
        OPENSSL_cleanse(plain.data(), plain.size());
        return QString();
    }
    plain.resize(total);
    QString result = QString::fromUtf8(plain);
    OPENSSL_cleanse(plain.data(), plain.size());
    return result;
}
