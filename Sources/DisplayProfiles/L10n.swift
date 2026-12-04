import SwiftUI

/// Lightweight localization (no resource bundle, so it works with the plain binary and build_app.sh).
/// Keys are the English strings (English = fallback). Override: `defaults write io.github.shaharharel21.DisplayProfiles lang he|en`.
enum L {
    static var isHebrew: Bool {
        if let o = UserDefaults.standard.string(forKey: "lang") { return o == "he" }
        return Locale.preferredLanguages.first?.hasPrefix("he") ?? false
    }
    static var direction: LayoutDirection { isHebrew ? .rightToLeft : .leftToRight }

    static func t(_ key: String) -> String { isHebrew ? (he[key] ?? key) : key }
    static func t(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), arguments: args)
    }

    static let he: [String: String] = [
        "Display Profiles": "פרופילי מסכים",
        "Connected displays: %d": "מסכים מחוברים: %d",
        "Active: %@": "פעיל: %@",
        "Profiles": "פרופילים",
        "No profiles yet": "אין פרופילים עדיין",
        "Connect your displays, arrange them in System Settings, then save the layout.": "חבר את המסכים, סדר אותם בהגדרות המערכת ושמור את הסידור.",
        "No profile matches this setup": "אין פרופיל שמתאים לסידור הזה",
        "Save current layout as profile…": "שמור סידור נוכחי כפרופיל…",
        "Edit profiles…": "ערוך פרופילים…",
        "Launch at login": "הפעל בכניסה למערכת",
        "Quit": "יציאה",
        "Profile name": "שם הפרופיל",
        "Office": "משרד",
        "Save": "שמור",
        "Cancel": "ביטול",
        "Select a profile": "בחר פרופיל",
        "Select a profile to edit its layout, or save the current one from the menu bar.": "בחר פרופיל לעריכת הסידור, או שמור את הנוכחי מתפריט הסרגל.",
        "Select a display to edit": "בחר מסך כדי לערוך",
        "Drag displays to arrange them. Edges snap together.": "גרור מסכים כדי לסדר אותם. הקצוות נצמדים.",
        "Apply changes": "החל שינויים",
        "Check for updates…": "בדוק אם יש עדכונים…",
        "Couldn't check for updates": "לא הצלחנו לבדוק אם יש עדכונים",
        "Check your internet connection and try again.": "בדוק את החיבור לאינטרנט ונסה שוב.",
        "DisplayProfiles %@ is available": "DisplayProfiles %@ זמינה",
        "You have %@. Download the new version and drag it into Applications to replace this one.": "מותקנת אצלך גרסה %@. הורד את הגרסה החדשה וגרור אותה לתיקיית Applications כדי להחליף את הנוכחית.",
        "Download": "הורדה",
        "Release notes": "מה חדש",
        "Later": "אחר כך",
        "You're up to date": "יש לך את הגרסה העדכנית",
        "DisplayProfiles %@ is the latest version.": "DisplayProfiles %@ היא הגרסה האחרונה.",
        "Saves the profile and applies it when its displays are connected.": "שומר את הפרופיל ומחיל אותו כשהמסכים שלו מחוברים.",
        "Main display": "מסך ראשי",
        "Resolution": "רזולוציה",
        "Mirror of": "שיקוף של",
        "Rotation": "סיבוב",
        "None": "ללא",
        "Display not connected – can't change resolution": "המסך לא מחובר – אי אפשר לשנות רזולוציה",
        "Delete": "מחק",
        "New profile": "פרופיל חדש",
        "Delete “%@”?": "למחוק את “%@”?",
        "Position": "מיקום",
        "Guide lines": "קווי עזר",
        "Shows this layout on your screens with a guide line through the middle display and every display next to it. Changes here move the screens at once: Save keeps them, turning the line off puts the screens back.": "מציג את הסידור על המסכים עם קו עזר שעובר דרך המסך האמצעי וכל מסך שצמוד אליו. שינויים כאן מזיזים את המסכים מיד: שמור משאיר אותם, וכיבוי הקו מחזיר את המסכים.",
        "Arrow keys move the selected display 1 pt, Shift+arrow 10 pt. It only slides along the edge it shares.": "החצים מזיזים את המסך הנבחר בנקודה אחת, Shift+חץ ב-10 נקודות. הוא זז רק לאורך הקצה המשותף.",
        "Adds a profile from the current layout": "מוסיף פרופיל מהסידור הנוכחי",
        "More than one display is needed": "נדרש יותר ממסך אחד",
        "Connect another display to save a profile. A profile stores how two or more displays are arranged.": "חבר מסך נוסף כדי לשמור פרופיל. פרופיל שומר את הסידור של שני מסכים או יותר.",
        "Connect a second display to save": "חבר מסך נוסף כדי לשמור",
        "OK": "אישור",
        "Ask to keep new layouts": "שאל אם לשמור סידורים חדשים",
        "Keep this layout?": "להשאיר את הסידור הזה?",
        "“%@” was applied. Reverting in %d s.": "„%@” הופעל. חוזר אחורה בעוד %d שנ׳.",
        "Keep": "השאר",
        "Revert": "החזר",
        "Reverted to previous layout": "חזרנו לסידור הקודם",
        "Couldn't revert to the previous layout": "לא הצלחנו לחזור לסידור הקודם",
        "Reverted, but a screen couldn't be rotated": "חזרנו, אבל לא הצלחנו לסובב מסך",
        "Displays changed, keeping this layout": "המסכים השתנו, משאירים את הסידור הזה",
        "Profile applied": "פרופיל הופעל",
        "Failed to apply profile": "הפעלת הפרופיל נכשלה",
        "Profile applied, but a screen couldn't be rotated": "הפרופיל הופעל, אבל לא הצלחנו לסובב מסך",
        "No matching profile": "אין פרופיל מתאים",
        "Connected displays: %d. Save the current layout as a profile.": "מסכים מחוברים: %d. שמור את הסידור הנוכחי כפרופיל.",
        "Shortcut": "קיצור מקשים",
        "Click to record": "לחץ כדי להקליט",
        "Type shortcut…": "הקש קיצור…",
        "Clear shortcut": "נקה קיצור",
        "Click, then press the keys. Esc cancels. It needs ⌘, ⌥ or ⌃.": "לחץ ואז הקש את המקשים. Esc מבטל. נדרש ⌘, ⌥ או ⌃.",
        "Add ⌘, ⌥ or ⌃ to the shortcut.": "הוסף ⌘, ⌥ או ⌃ לקיצור.",
        "Try ⌃⌥ or ⌃⌥⌘ plus a key.": "נסה ⌃⌥ או ⌃⌥⌘ ומקש.",
        "This shortcut couldn't be turned on. Another app may be using it.": "לא הצלחנו להפעיל את הקיצור הזה. ייתכן שאפליקציה אחרת משתמשת בו.",
        "Already used by “%@”. Pick another shortcut.": "כבר בשימוש אצל “%@”. בחר קיצור אחר.",
        "macOS already uses this shortcut, so it may not work.": "macOS כבר משתמשת בקיצור הזה, ולכן ייתכן שלא יעבוד.",
        "%@ is used by every app. Try ⌃⌥ or ⌃⌥⌘.": "%@ בשימוש בכל אפליקציה. נסה ⌃⌥ או ⌃⌥⌘.",
        "Profile not applied": "הפרופיל לא הופעל",
        "The displays for “%@” aren't connected.": "המסכים של “%@” לא מחוברים.",
        "Turn off guide lines to switch profiles": "כבה את קווי העזר כדי לעבור בין פרופילים.",
    ]
}
