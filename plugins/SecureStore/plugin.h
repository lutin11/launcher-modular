#ifndef SECURESTORE_PLUGIN_H
#define SECURESTORE_PLUGIN_H

#include <QQmlExtensionPlugin>

class SecureStorePlugin : public QQmlExtensionPlugin
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)
public:
    void registerTypes(const char *uri) override;
};

#endif // SECURESTORE_PLUGIN_H
