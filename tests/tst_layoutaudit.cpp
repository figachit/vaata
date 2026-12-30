#include <QQmlComponent>
#include <QQmlEngine>
#include <QQuickItem>
#include <QQuickWindow>
#include <QTest>

#include "LayoutAudit.h"

class TstLayoutAudit : public QObject {
    Q_OBJECT

private slots:
    void finds_data()
    {
        QTest::addColumn<QByteArray>("body");
        QTest::addColumn<QString>("problem");
        const QByteArray lorem = "'The picks of the week, chosen from what you have watched and liked before'";
        QTest::newRow("fits") << QByteArray("Text { text: 'Audio' }") << "";
        QTest::newRow("wider") << QByteArray("Text { width: 20; text: 'Audio track' }") << "text wider than its box";
        QTest::newRow("elided") << QByteArray("Text { width: 40; elide: Text.ElideRight; text: 'Audio track' }") << "";
        QTest::newRow("word") << QByteArray("Text { width: 20; wrapMode: Text.WordWrap; text: 'Dolby' }")
                              << "a word wider than its box";
        QTest::newRow("taller") << QByteArray("Text { width: 200; height: 20; wrapMode: Text.WordWrap; text: " + lorem + " }")
                                << "text taller than its box";
        QTest::newRow("squeezed") << QByteArray("Text { width: 90; wrapMode: Text.WordWrap; text: " + lorem + " }") << "squeezed";
        QTest::newRow("squeezed and cut") << QByteArray(
            "Text { width: 90; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; text: " + lorem + " }")
                                          << "squeezed";
        QTest::newRow("wrapped") << QByteArray("Text { width: 300; wrapMode: Text.WordWrap; text: " + lorem + " }") << "";
        QTest::newRow("off the window") << QByteArray("Text { x: 380; text: 'Audio track' }") << "cut off at the side";
        QTest::newRow("clipped") << QByteArray("Item { width: 40; height: 40; clip: true; Text { text: 'Audio track' } }")
                                 << "cut off at the side";
        QTest::newRow("scrolls") << QByteArray(
            "Flickable { width: 40; height: 40; clip: true; contentWidth: 300; Text { text: 'Audio track' } }")
                                 << "";
        QTest::newRow("scrolls by its margins") << QByteArray(
            "Flickable { width: 40; height: 40; clip: true; contentWidth: 30; leftMargin: 20; Text { text: 'Audio track' } }")
                                                << "";
        QTest::newRow("out of a button") << QByteArray("T.Button { width: 40; height: 40; Text { text: 'Audio track' } }")
                                         << "sticks out of its control";
        QTest::newRow("caption under a button")
            << QByteArray("T.Button { x: 100; width: 40; height: 40; Text { y: 44; text: 'Audio track' } }") << "";
        QTest::newRow("overlap") << QByteArray("Item { Text { text: 'Audio' } Text { x: 10; text: 'Track' } }")
                                 << "texts on each other";
        QTest::newRow("hidden") << QByteArray("Item { Text { text: 'Audio' } Text { x: 10; opacity: 0; text: 'Track' } }") << "";
        QTest::newRow("row") << QByteArray("Row { Text { text: 'Audio' } Text { text: 'Track' } }") << "";
    }

    void finds()
    {
        QFETCH(QByteArray, body);
        QFETCH(QString, problem);
        QQmlEngine engine;
        QQmlComponent component(&engine);
        component.setData("import QtQuick\nimport QtQuick.Templates as T\nItem { width: 400; height: 300; " + body + " }",
                          QUrl());
        const std::unique_ptr<QObject> object(component.create());
        auto *root = qobject_cast<QQuickItem *>(object.get());
        QVERIFY2(root, qPrintable(component.errorString()));
        QQuickWindow window;
        window.resize(400, 300);
        root->setParentItem(window.contentItem());
        window.show();
        QVERIFY(QTest::qWaitForWindowExposed(&window));
        const QStringList found = LayoutAudit::run(root);
        if (problem.isEmpty())
            QCOMPARE(found, QStringList());
        else
            QVERIFY2(found.size() == 1 && found.first().contains(problem), qPrintable(found.join('\n')));
    }
};

QTEST_MAIN(TstLayoutAudit)
#include "tst_layoutaudit.moc"
