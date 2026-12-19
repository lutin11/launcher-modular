#pragma once

#include <QObject>

class QQmlContext;

// Live switch for the DEBUG_MODE context property.
//
// DEBUG_MODE has to stay a context property: the pages, including the custom
// ones under ~/.launchermodular/pages, read it by that name (the page contract
// documented in docs/ARCHITECTURE.md), and QML refuses a declared property
// whose name begins with an upper case letter. Only C++ can therefore change
// its value while the application runs, which is what a device needs: the
// alternative was recompiling main.cpp to read a single console.log.
//
// QML writes the stored switch here (see the Binding of qml/Main.qml). Each
// page reads DEBUG_MODE where it needs it, in an « if (DEBUG_MODE)
// console.log(...) », so the new value is taken into account from the next one,
// without restarting the application.
class DebugFlags : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
public:
    explicit DebugFlags(QQmlContext *rootContext, bool enabled = false,
                        QObject *parent = nullptr);
    bool enabled() const;
    void setEnabled(bool enabled);

signals:
    void enabledChanged();

private:
    // Makes the value visible under the name the pages use.
    void publish();

    QQmlContext *m_context;
    bool m_enabled;
};
