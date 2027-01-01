set -euo pipefail
stage=$1
output=$2
mkdir -p "$stage/.background"
swift - "$stage/.background/install.png" <<'SWIFT'
import AppKit

let image = NSImage(size: NSSize(width: 560, height: 300))
image.lockFocus()
NSColor.white.setFill()
NSRect(origin: .zero, size: image.size).fill()
func draw(_ text: String, y: CGFloat, font: NSFont) {
    let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.black]
    let width = text.size(withAttributes: attributes).width
    text.draw(at: CGPoint(x: (560 - width) / 2, y: y), withAttributes: attributes)
}
draw("⟶", y: 166, font: .systemFont(ofSize: 54))
draw("Taalam", y: 31, font: .boldSystemFont(ofSize: 30))
image.unlockFocus()
let bitmap = NSBitmapImageRep(data: image.tiffRepresentation!)!
try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
SWIFT

work=$(mktemp -d)
hdiutil create -volname Taalam -srcfolder "$stage" -format UDRW "$work/layout.dmg"
hdiutil attach -nobrowse -mountpoint "$work/mount" "$work/layout.dmg"
trap 'hdiutil detach "$work/mount"' EXIT
osascript - "$work/mount" <<'APPLESCRIPT'
on run argv
    set rootFolder to POSIX file (item 1 of argv) as alias
    tell application "Finder"
        tell folder rootFolder
            open
            set current view of container window to icon view
            set toolbar visible of container window to false
            set statusbar visible of container window to false
            set bounds of container window to {150, 150, 710, 478}
            set opts to icon view options of container window
            set arrangement of opts to not arranged
            set icon size of opts to 110
            set background picture of opts to file ".background:install.png"
            set position of item "Taalam.app" to {108, 100}
            set position of item "Applications" to {452, 100}
            update without registering applications
            delay 2
            close
        end tell
    end tell
end run
APPLESCRIPT
test -s "$work/mount/.DS_Store"
hdiutil detach "$work/mount"
trap - EXIT
hdiutil convert "$work/layout.dmg" -format UDZO -o "$output"
rm "$work/layout.dmg"
rmdir "$work"
