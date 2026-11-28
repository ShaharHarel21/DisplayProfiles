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
        "Apply automatically": "החלה אוטומטית",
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
        "Apply now": "החל עכשיו",
        "Main display": "מסך ראשי",
        "Resolution": "רזולוציה",
        "Mirror of": "שיקוף של",
        "None": "ללא",
        "Display not connected – can't change resolution": "המסך לא מחובר – אי אפשר לשנות רזולוציה",
        "Delete": "מחק",
        "New profile": "פרופיל חדש",
        "Align with guide lines…": "יישור עם קווי עזר…",
        "Auto align": "יישור אוטומטי",
        "Align tops": "יישור לפי הקצה העליון",
        "Align centers": "יישור לפי המרכז",
        "Align bottoms": "יישור לפי הקצה התחתון",
        "Lines each display up with its neighbour, starting from the main display. Displays above or below are centred.": "מיישר כל מסך מול השכן שלו, החל מהמסך הראשי. מסכים מעל או מתחת ממורכזים.",
        "Connect this profile's displays and select one to align it.": "חבר את המסכים של הפרופיל ובחר מסך כדי ליישר אותו.",
        "Moving %@": "מזיז את %@",
        "Arrow keys move it 1 pt, Shift 10 pt. Return keeps, Esc cancels.": "החצים מזיזים נקודה אחת, Shift מזיז 10. Return שומר, Esc מבטל.",
        "Point at the seam and nudge until the lines run straight across.": "הצבע על הגבול בין המסכים והזז עד שהקווים עוברים ישר.",
        "Adds a profile from the current layout": "מוסיף פרופיל מהסידור הנוכחי",
        "Profile applied": "פרופיל הופעל",
        "Failed to apply profile": "הפעלת הפרופיל נכשלה",
        "No matching profile": "אין פרופיל מתאים",
        "Connected displays: %d. Save the current layout as a profile.": "מסכים מחוברים: %d. שמור את הסידור הנוכחי כפרופיל.",
    ]
}
