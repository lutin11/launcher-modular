#include <QtQml>
#include "plugin.h"
#include "xmltvhelper.h"

void XmltvHelperPlugin::registerTypes(const char *uri)
{
    qmlRegisterSingletonType<XmltvHelper>(uri, 1, 0, "XmltvHelper",
        [](QQmlEngine *, QJSEngine *) -> QObject * { return new XmltvHelper; });
}
