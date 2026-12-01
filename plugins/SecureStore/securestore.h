#ifndef SECURESTORE_H
#define SECURESTORE_H

#include <QObject>
#include <QString>

// Small encryption helper for the passwords saved by the launcher.
//
// The settings backend stores plain strings, so credentials are encrypted by
// this singleton before they reach QSettings/Settings. The AES-256-GCM key is
// generated once and kept in a separate 0600 file in the application config
// directory. This protects a copied settings file from containing a readable
// password; it is not a substitute for an OS keyring against a local attacker
// able to read both files.
class SecureStore : public QObject
{
    Q_OBJECT
public:
    explicit SecureStore(QObject *parent = nullptr);
    ~SecureStore() override;

    Q_INVOKABLE QString encrypt(const QString &plainText);
    Q_INVOKABLE QString decrypt(const QString &storedText);
    // Whether the encryption key could be loaded or created and persisted.
    // Callers must not offer to store a secret when this returns false:
    // encrypt() then refuses to run instead of storing plain text.
    Q_INVOKABLE bool keyReady();

private:
    QByteArray key();
    QString keyPath() const;

    QByteArray m_key;
};

#endif // SECURESTORE_H
