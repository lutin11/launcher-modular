#ifndef XMLTVHELPER_PLUGIN_H
#define XMLTVHELPER_PLUGIN_H

#include <QQmlExtensionPlugin>

class XmltvHelperPlugin : public QQmlExtensionPlugin
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)
public:
    void registerTypes(const char *uri) override;
};

#endif // XMLTVHELPER_PLUGIN_H
