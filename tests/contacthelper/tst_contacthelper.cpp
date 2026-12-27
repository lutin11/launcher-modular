// Test du garde-fou de journalisation de ContactHelper (SECU.md §S11).
//
// Ce qui est testé est le seul comportement du plugin observable sans
// répertoire de contacts : ses traces ne doivent pas paraître dans une
// version publiée. getContactById() écrivait en effet l'identifiant du
// contact, puis le prénom et le nom trouvés, dans le journal système à chaque
// appel — donc dans toute capture de journaux et dans tout rapport de bug.
//
// La limite, écrite ici pour que le vert ne soit pas sur-interprété :
// verboseLogs() lit LAUNCHERMODULAR_DEBUG une seule fois (une `static`, comme
// dans Terminalaccess). Un processus ne peut donc démontrer qu'UN des deux
// états. CMakeLists.txt enregistre le même binaire deux fois dans ctest, le
// second avec la variable posée ; `tests/run.sh` construit en Release, donc
// sans QT_DEBUG, et c'est bien la variable d'environnement qui décide.
//
// Le contenu réel d'un contact n'est pas testable ici : il n'y a pas de
// gestionnaire « galera » dans l'image Clickable. L'appel est fait avec un
// identifiant inventé, et le test vérifie au passage qu'il ne fait pas tomber
// l'application et qu'il ne renvoie rien.

#include <QtTest>
#include <QStringList>
#include <QVariantMap>

#include "contacthelper.h"

namespace {
QStringList captured;

void capture(QtMsgType, const QMessageLogContext &, const QString &text)
{
    captured << text;
}

bool anyLineContains(const QString &needle)
{
    for (const QString &line : captured) {
        if (line.contains(needle, Qt::CaseInsensitive))
            return true;
    }
    return false;
}
} // namespace

class TestContactHelper : public QObject {
    Q_OBJECT

private slots:
    void tracesFollowTheSwitch();
};

void TestContactHelper::tracesFollowTheSwitch()
{
    const bool requested = qEnvironmentVariableIsSet("LAUNCHERMODULAR_DEBUG");

    captured.clear();
    QtMessageHandler previous = qInstallMessageHandler(capture);
    ContactHelper helper;
    const QVariantMap contact =
        helper.getContactById(QStringLiteral("urn:nuri:qttest:aucun-contact"));
    qInstallMessageHandler(previous);

    // Un identifiant qui n'existe pas ne doit produire ni valeur inventée, ni
    // arrêt du processus : c'est le chemin que la QML emprunte quand le
    // répertoire n'a pas répondu.
    QVERIFY2(contact.isEmpty(),
             qPrintable(QStringLiteral("Le plugin a renvoyé des données pour un "
                                       "identifiant inventé: %1")
                        .arg(contact.value(QStringLiteral("firstName")).toString())));

    const bool traceSeen = anyLineContains(QStringLiteral("contactid"));

    if (requested) {
        QVERIFY2(traceSeen,
                 "LAUNCHERMODULAR_DEBUG est posé et aucune trace n'est émise : "
                 "le garde-fou n'ouvre plus rien, un debug utile est perdu.");
    } else {
        QVERIFY2(!traceSeen,
                 "Aucune variable d'environnement n'est posée et le plugin a "
                 "quand même écrit l'identifiant du contact dans le journal. "
                 "C'est la fuite que SECU.md §S11 est censée fermer.");
    }
}

QTEST_MAIN(TestContactHelper)
#include "tst_contacthelper.moc"
