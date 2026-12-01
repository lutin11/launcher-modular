#include <QtQml>
#include "plugin.h"
#include "securestore.h"

void SecureStorePlugin::registerTypes(const char *uri)
{
    qmlRegisterSingletonType<SecureStore>(uri, 1, 0, "SecureStore",
        [](QQmlEngine *, QJSEngine *) -> QObject * { return new SecureStore; });
}
