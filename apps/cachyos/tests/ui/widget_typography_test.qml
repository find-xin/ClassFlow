import QtQuick
import QtQuick.Window
import "../../packaging/plasmoids/org.classflow.ClassFlow/contents/ui"

Window {
    id: win
    width: 656; height: 400; visible: true
    WidgetWeekGrid {
        id: grid
        width: 648; height: 308
        days: []
    }
    WidgetHeaderBar {
        id: compactHeader
        compact: true
    }
    function check(cond, msg) {
        if (!cond) { console.log("TYPOGRAPHY_TEST_FAIL: " + msg); return false }
        return true
    }
    Component.onCompleted: {
        var ok = true
        var wide30 = grid.gridCardTypography(30, 80, false, true, true, 1, "课程", 4, 4)
        ok = check(wide30.titleFontSize === 8.5 && wide30.footerFontSize === 7.0, "wide 30") && ok
        var wide52 = grid.gridCardTypography(52, 80, false, true, true, 1, "课程", 4, 4)
        ok = check(wide52.titleFontSize === 9.5 && wide52.footerFontSize === 7.5, "wide 52 tier") && ok
        var wide70 = grid.gridCardTypography(70, 80, false, true, true, 1, "课程", 4, 4)
        ok = check(wide70.titleFontSize === 10.5 && wide70.footerFontSize === 7.5, "wide 70 tier") && ok
        ok = check(wide70.titleLineLimit > wide30.titleLineLimit, "tall card line budget") && ok
        var dense52 = grid.gridCardTypography(52, 40, true, true, true, 1, "课程", 4, 4)
        ok = check(dense52.titleFontSize === 9.0 && dense52.footerFontSize === 7.0, "dense 52 tier") && ok
        var dense70 = grid.gridCardTypography(70, 40, true, true, true, 1, "课程", 4, 4)
        ok = check(dense70.titleFontSize === 10.0 && dense70.footerFontSize === 7.0, "dense 70 tier") && ok
        var noFooter = grid.gridCardTypography(52, 80, false, true, false, 1, "", 4, 4)
        ok = check(noFooter.showFooter === false && noFooter.titleFontSize === 9.5, "no footer") && ok
        ok = check(compactHeader.implicitHeight === 19, "compact single-line header height") && ok
        if (ok) console.log("TYPOGRAPHY_TEST_PASS")
        Qt.exit(ok ? 0 : 1)
    }
}
