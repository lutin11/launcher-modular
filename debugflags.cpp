#include "debugflags.h"

#include <QQmlContext>

DebugFlags::DebugFlags(QQmlContext *rootContext, bool enabled, QObject *parent)
    : QObject(parent)
    , m_context(rootContext)
    , m_enabled(enabled)
{
    publish();
}

bool DebugFlags::enabled() const
{
    return m_enabled;
}

void DebugFlags::setEnabled(bool enabled)
{
    if (m_enabled == enabled) {
        return;
    }
    m_enabled = enabled;
    publish();
    emit enabledChanged();
}

// Registering the value again under the same name replaces it and notifies the
// bindings which read it (QQmlContext::propertyValueChanged). The name has to
// be spelled out here: it is the one the pages use.
void DebugFlags::publish()
{
    m_context->setContextProperty(QStringLiteral("DEBUG_MODE"), m_enabled);
}
