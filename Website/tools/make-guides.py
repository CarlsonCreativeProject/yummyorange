#!/usr/bin/env python3
"""Writes the website's task pages ("guides"), the guides hub, sitemap.xml, robots.txt and llms.txt into public/.

Each guide answers one job people search for (edit a PDF, HEIC to JPG, save an Instagram video...) the way YummyOrange
does it, with steps, what else it can do and a short FAQ, plus JSON-LD (breadcrumbs, FAQ) that search engines and AI
assistants read. Every claim must be true of the app. Run after editing:

    python3 Website/tools/make-guides.py

A guide's "updated" is the day its words last changed in substance; it is its date on the page, in its JSON-LD and in
the sitemap. Leave it alone for a typo or a template change. "ways" compares the other ways to do the job on a Mac,
with Apple's own instructions linked, so the page answers the question even for someone who won't install anything.
"""
import datetime
import html
import json
import pathlib
import re

SITE = "https://yummyorange.com"
PUBLIC = pathlib.Path(__file__).resolve().parent.parent / "public"
TODAY = "2026-11-28"
ORG = {"@type": "Organization", "@id": f"{SITE}/#org", "name": "Epoxlab LLC", "url": "https://epoxlab.com"}

# Apple's own instructions, linked from the guides that compare the built-in ways.
APPLE_CONVERT_IMAGE = "https://support.apple.com/guide/mac-help/mchl97ff9142/mac"
APPLE_HEIF = "https://support.apple.com/en-us/116944"
APPLE_PREVIEW_PDF = "https://support.apple.com/guide/preview/prvw11580/mac"
APPLE_MOV_MP4 = "https://support.apple.com/en-us/120755"
REPO = "https://github.com/furqan4545/yummyorange"

APPLE_SCREEN_RECORDING_GUIDE = "https://support.apple.com/guide/mac-help/mh26782/mac"
X_VIDEO_HELP = "https://help.x.com/en/using-x/x-videos"
X_ARCHIVE_HELP = "https://help.x.com/en/managing-your-account/how-to-download-your-x-archive"
SCREEN_RECORDING_WAY = ("Screen recording", f"Built into macOS: press <strong>⇧⌘5</strong>, choose to record the screen or a part of it, then play the post. Works for anything you can watch, but in real time, and the sound option in <strong>Options</strong> is a microphone. It saves a .mov. See <a href=\"{APPLE_SCREEN_RECORDING_GUIDE}\">Apple’s guide to screen recording on a Mac</a>.")
WEBSITES_WAY = ("Downloader websites", "Paste the post’s link into a downloader site. Nothing to install, but they usually show ads, and you hand the link to a stranger’s site, which fetches the video for you.")
GMAIL_LIMITS = "https://support.google.com/mail/answer/6584"
OUTLOOK_LIMITS = "https://support.microsoft.com/en-us/office/sending-limits-in-outlook-com-279ee200-594c-40f0-9ec8-bb6af7735c2e"
YAHOO_LIMITS = "https://help.yahoo.com/kb/sln5673.html"
ICLOUD_MAIL_LIMITS = "https://support.apple.com/en-us/102198"
MAIL_DROP_LIMITS = "https://support.apple.com/en-us/108329"
APPLE_MAIL_DROP = "https://support.apple.com/guide/mail/mlhlp1050/mac"
APPLE_ICLOUD_SHARE = "https://support.apple.com/guide/mac-help/mchl91854a7a/mac"
APPLE_QT_EXPORT = "https://support.apple.com/guide/quicktime-player/qtp20e395859/mac"
APPLE_QT_TRIM = "https://support.apple.com/guide/quicktime-player/qtpf2115f6fd/mac"
APPLE_ENCODE_FINDER = "https://support.apple.com/guide/quicktime-player/qtp797f6599f/mac"
APPLE_SCREEN_RECORDING = "https://support.apple.com/en-us/102618"
DISCORD_FILES = "https://support.discord.com/hc/en-us/articles/25444343291031-File-Attachments-FAQ"
APPLE_PREVIEW_REDUCE = "https://support.apple.com/guide/preview/reduce-the-size-of-a-pdf-prvw1509/mac"
APPLE_COLORSYNC_FILTERS = "https://support.apple.com/guide/colorsync-utility/add-or-modify-quartz-filters-csync006/mac"
ADOBE_COMPRESS_PDF = "https://www.adobe.com/acrobat/online/compress-pdf.html"
APPLE_PREVIEW_CONVERT = "https://support.apple.com/guide/preview/convert-image-file-types-prvw1012/mac"
APPLE_AUTOMATOR = "https://support.apple.com/guide/automator/create-workflows-aut7cac58839/mac"
APPLE_PHOTOS_LOCATION = "https://support.apple.com/guide/personal-safety/manage-location-metadata-in-photos-ips0d7a5df82/web"
APPLE_PHOTOS_SETTINGS = "https://support.apple.com/guide/photos/photos-settings-pht5156cc968/mac"
APPLE_PREVIEW_LOCATION = "https://support.apple.com/guide/preview/prvw19865/mac"
EXIFTOOL = "https://exiftool.org/"
APPLE_TRANSFER = "https://support.apple.com/en-us/120267"
APPLE_MEDIA_WONT_PLAY = "https://support.apple.com/en-us/102644"
MS_HEVC = "https://apps.microsoft.com/detail/9NMZLZ57R3T7"
MS_CODECS = "https://support.microsoft.com/en-us/windows/codecs-in-media-player-d5c2cdcd-83a2-4805-abb0-c6888138e456"
VLC_CONVERT = "https://docs.videolan.me/vlc-user/desktop/3.0/en/basic/tipsandtricks/index.html"
HANDBRAKE_FEATURES = "https://handbrake.fr/features.php"
FFMPEG_STREAMCOPY = "https://ffmpeg.org/ffmpeg.html#Streamcopy"
TANGERINE_APP_STORE = "https://apps.apple.com/us/app/tangerine-file-converter/id6813034065?mt=12"
OPENSHELF = "https://github.com/Manan-Santoki/OpenShelf"
FILEE = "https://filee.sh/"
PERMUTE = "https://software.charliemonroe.net/permute/"
SETAPP_PRICING = "https://setapp.com/pricing"
SHUTTER_ENCODER = "https://www.shutterencoder.com/"
APPLE_SHORTCUTS_CONVERT = "https://support.apple.com/guide/shortcuts-mac/apd1d9413cfb/mac"
QT_SPLIT = "https://support.apple.com/guide/quicktime-player/split-a-movie-into-clips-qtpa2d90df3d/mac"
IMOVIE_SPLIT = "https://support.apple.com/guide/imovie/move-and-split-clips-mov16b2ea79a/mac"
IMOVIE_EXPORT = "https://support.apple.com/guide/imovie/export-a-movie-trailer-or-clip-as-a-file-move6e0cb2ad/mac"
PHOTOS_VIDEO = "https://support.apple.com/guide/photos/change-a-video-phte8a1fcd79/mac"
FFMPEG_SEGMENT = "https://ffmpeg.org/ffmpeg-formats.html#segment_002c-stream_005fsegment_002c-ssegment"
IMOVIE_VOLUME = "https://support.apple.com/guide/imovie/change-audio-volume-mov3b5ded23e/mac"
GARAGEBAND_MOVIE = "https://support.apple.com/guide/garageband/gbnd46f9a000/mac"
FCP = "https://www.apple.com/final-cut-pro/"
FCP_VOLUME = "https://support.apple.com/guide/final-cut-pro/adjust-volume-verc1fabb77/mac"
FCP_TEST_TONE = "https://support.apple.com/guide/final-cut-pro-logic-effects/test-oscillator-lgex93892b2c/mac"
FCP_TRACK = "https://support.apple.com/guide/final-cut-pro/track-an-effect-to-a-moving-object-ver02684fa6a/mac"
AUDACITY_GENERATORS = "https://www.audacityteam.org/manual/generators/"
IMOVIE_EFFECTS = "https://support.apple.com/guide/imovie/add-video-effects-movd17f56aaa/mac"
IMOVIE_PIP = "https://support.apple.com/guide/imovie/create-a-picture-in-picture-effect-mova1aaa682b/mac"
RESOLVE = "https://www.blackmagicdesign.com/products/davinciresolve"
FACTS = "Free and open source (MIT) · macOS 13 Ventura or later · Apple silicon · about 7 MB"
APP_ID = f"{SITE}/#app"

LINK_NOTES = [
    "The first time, YummyOrange asks before downloading <a href=\"https://github.com/yt-dlp/yt-dlp\">yt-dlp</a>, the free, open-source downloader it uses (about 37 MB), from yt-dlp’s own GitHub page, and keeps it only if it matches yt-dlp’s published checksum.",
    "For a post that only signed-in visitors can see, YummyOrange asks, every time, before using your sign-in from the browser you dragged the link from (Chrome, Edge, Firefox, Brave, Vivaldi or Opera).",
    "Nothing goes through a website or server of ours: the video comes straight from the site to your Mac.",
    "Please download only your own posts, or posts whose owner allows it.",
]

GUIDES = [
    {
        "slug": "edit-pdf-on-mac", "group": "PDF",
        "title": "Edit PDF text on Mac for free, in the same font – YummyOrange",
        "desc": "Change the words already in a PDF on your Mac, in the PDF’s own font, even on scanned pages with recognized text. Preview can’t. Free, nothing uploaded.",
        "h1": "Edit PDF text on a Mac",
        "short": "Change a line of a PDF’s text in its own font, or add text.",
        "updated": "2026-12-05",
        "lede": "To change the words in a PDF on a Mac, open it in YummyOrange’s <strong>Edit PDF</strong>, click the line and type: the new words keep the PDF’s own font, size and colour. Preview, which comes with the Mac, can only add text on top. Edit PDF is free, runs on your Mac with nothing uploaded, and saves “name edited.pdf” next to the original, which it never changes.",
        "figure_alt": "The Edit PDF window with a quote open, its title line selected for editing in the PDF’s own font.",
        "how": "edit a PDF",
        "steps": [
            "Open YummyOrange. It lives in the menu bar.",
            "Start dragging the PDF from Finder or the desktop, and press <strong>⌘ Command</strong>. The Tools wheel opens under the pointer.",
            "Let go on <strong>Edit PDF…</strong>. A window opens with the page.",
            "Click a line and change its words, or add text where you need it.",
            "Save. “name edited.pdf” appears beside the original. It is saved as an incremental update, so the rest of the file stays exactly as it was.",
        ],
        "ways_title": "Ways to edit a PDF on a Mac",
        "ways": [
            ("YummyOrange Edit PDF", "Changes the text already on the page, line by line, in its own font; a letter the PDF’s font lacks is brought in from a font on your Mac. Also adds and moves text, highlights and signs. Before saving it checks that nothing else on the page moved."),
            ("Preview", f"Adds text boxes, notes, highlights and signatures on top of the page, fills in forms and redacts, but it can’t change the text that’s there. See <a href=\"{APPLE_PREVIEW_PDF}\">Apple’s guide to marking up a PDF in Preview</a>."),
            ("Word or Pages", "For a big rewrite: drag the PDF, press <strong>⇧ Shift</strong>, let go on <strong>DOCX</strong>, edit it in Word or Pages, then export a PDF. The layout can shift on the way."),
        ],
        "more_title": "More you can do with a PDF",
        "more": [
            "<strong>Organize…</strong> pages: reorder, rotate, duplicate, delete and insert.",
            "<strong>Merge</strong> two or more PDFs into one, or <strong>Split Pages</strong> into one PDF per page.",
            "<strong>Compress</strong>, or <strong>Compress to…</strong> a size in MB for an email limit: <a href=\"compress-pdf-to-1mb-on-mac\">how to get a PDF under 1 MB</a>.",
            "<strong>Add Password</strong> or <strong>Remove Password</strong>, make a <strong>PDF/A</strong> copy, <strong>Strip Metadata</strong>, <strong>Extract Text</strong>.",
            "Convert it with <strong>⇧ Shift</strong>: to Word (DOCX), TXT, Markdown, EPUB, PPTX, XLSX, PNG, JPG or SVG.",
        ],
        "faq": [
            ("Can Preview edit the text in a PDF?", f"No. <a href=\"{APPLE_PREVIEW_PDF}\">Apple’s Preview guide</a> says you can’t edit the text of a PDF in Preview. You can add text boxes, notes and signatures on top of it."),
            ("Will the new text match the font?", "Yes. Edit PDF draws your words in the line’s own font, size and colour. A PDF often carries only the letters it uses, so a new one may be missing, for example a “€” in a quote that had none. YummyOrange then brings that letter in from a font on your Mac."),
            ("Can I edit a scanned PDF?", "Yes, when the scan has recognized text (OCR): the old words are covered in the paper’s colour and the new ones are drawn in the closest matching font. On a scan with no recognized text you can’t change the words, but you can add text."),
            ("Can I edit a password-protected PDF?", "Remove the password first: drag the PDF, press <strong>⌘ Command</strong> and let go on <strong>Remove Password</strong>, then type its password. Edit the unlocked copy that appears next to it."),
            ("Is it really free?", f"Yes. YummyOrange is free and open source under the MIT licence, with <a href=\"{REPO}\">its code on GitHub</a>. There’s no account, no watermark and no trial."),
            ("Is my PDF uploaded anywhere?", "No. Editing happens on your Mac and the PDF never leaves it."),
            ("Which Macs does it run on?", "Macs with Apple silicon and macOS 13 Ventura or later."),
        ],
        "related": ["pdf-to-word-on-mac", "compress-pdf-to-1mb-on-mac", "pdf-to-jpg-on-mac"],
    },
    {
        "slug": "pdf-to-word-on-mac", "group": "PDF",
        "title": "Convert PDF to Word (DOCX) on Mac for free – YummyOrange",
        "desc": "Turn a PDF into an editable Word document on your Mac: drag it, press Shift, let go on DOCX. Also TXT, Markdown, EPUB, PPTX, XLSX and images. Free, nothing uploaded.",
        "h1": "Convert a PDF to Word on a Mac",
        "short": "PDF to an editable DOCX, and to TXT, Markdown, EPUB, PPTX, XLSX or images.",
        "lede": "Drag the PDF, press <strong>⇧ Shift</strong> and let go on <strong>DOCX</strong>: YummyOrange saves an editable Word document next to the PDF. It’s free and open source, works on your Mac with nothing uploaded, and never changes the original.",
        "how": "convert a PDF to Word",
        "steps": [
            "Open YummyOrange from the menu bar.",
            "Start dragging the PDF and press <strong>⇧ Shift</strong>. The Convert wheel opens with the formats a PDF can become.",
            "Let go on <strong>DOCX</strong>.",
            "“name.docx” is saved beside the PDF, ready to open in Word or Pages.",
        ],
        "more_title": "Everything a PDF can become",
        "more": [
            "<strong>DOCX</strong> (Word), <strong>EPUB</strong>, <strong>PPTX</strong> and <strong>XLSX</strong>.",
            "<strong>TXT</strong> and <strong>Markdown</strong>: the text reflowed, with text recognition (OCR) for scanned pages.",
            "<strong>PNG</strong>, <strong>JPG</strong> and <strong>SVG</strong> images of its pages: <a href=\"pdf-to-jpg-on-mac\">every page as a JPG</a>.",
            "Several PDFs at once: select them all and drag them together.",
            "The other way round too: Word (DOCX, DOC), RTF, HTML, TXT, Markdown, ODT and Pages documents convert to PDF.",
        ],
        "faq": [
            ("Is the Word file editable?", "Yes. The text comes across as editable text. A very complex layout may need tidying in Word or Pages."),
            ("Does it upload my PDF?", "No. The conversion runs on your Mac; nothing is sent anywhere."),
            ("Is it free?", "Yes. YummyOrange is free and open source under the MIT licence."),
        ],
        "related": ["edit-pdf-on-mac", "pdf-to-jpg-on-mac", "convert-files-on-mac"],
    },
    {
        "slug": "compress-pdf-to-1mb-on-mac", "group": "PDF",
        "title": "Compress PDF to 1 MB on Mac: 4 free ways – YummyOrange",
        "desc": "Shrink a PDF to 1 MB, 2 MB or any size on a Mac for an email or upload limit, in one drag or with Preview. What each way does to the pictures and text.",
        "h1": "Compress a PDF to 1 MB on a Mac",
        "short": "A PDF made to fit 1 MB, 2 MB or any limit you type.",
        "tile": "PDF to 1 MB",
        "updated": "2026-12-05",
        "figure_alt": "The Tools wheel open under a dragged PDF, the pointer on Compress To, with Compress, Split Pages, Edit PDF and the other PDF tools around it.",
        "lede": "To compress a PDF to 1 MB on a Mac, drag it, press <strong>⌘ Command</strong>, let go on <strong>Compress to…</strong> in YummyOrange and type 1. It tries stronger and stronger picture settings and keeps the sharpest copy that fits, or says how small it could get. Preview, which comes with the Mac, also shrinks PDFs, but can’t aim at a size.",
        "how": "compress a PDF to 1 MB",
        "steps": [
            "Open YummyOrange. It lives in the menu bar.",
            "Start dragging the PDF and press <strong>⌘ Command</strong>. The Tools wheel opens under the pointer.",
            "Let go on <strong>Compress to…</strong>. In <strong>At most</strong>, type 1 (it’s in MB) and click <strong>Compress</strong>.",
            "“name compressed.pdf” is saved beside the original, at 1 MB or less. If no copy fits, YummyOrange says the smallest size it made and saves nothing.",
        ],
        "ways_title": "Four ways to shrink a PDF on a Mac",
        "ways": [
            ("YummyOrange Compress to…", "Type a size in MB. It saves the PDF’s pictures as JPEG at stronger and stronger settings, from 200 down to 36 DPI, and keeps the first copy that fits. Text and drawings are left as they are. <strong>Compress</strong>, beside it, makes one smaller copy with no size to aim at."),
            ("Preview", f"Open the PDF, choose <strong>File › Export</strong>, pick <strong>Reduce File Size</strong> from the Quartz Filter menu and save under a new name. There’s no size to aim at, so check the result. Apple notes the result may be of lower quality. See <a href=\"{APPLE_PREVIEW_REDUCE}\">Apple’s guide to reducing a PDF’s size</a>."),
            ("ColorSync Utility", f"Comes with the Mac, in Applications › Utilities. Make your own Quartz filter with the picture size and compression you choose, open the PDF, pick the filter and click <strong>Apply</strong>, which changes that file, so use a copy. See <a href=\"{APPLE_COLORSYNC_FILTERS}\">Apple’s guide to Quartz filters</a>."),
            ("Adobe Acrobat online", f"Upload the PDF in a browser and choose High, Medium or Low compression. In December 2026 it is free with limited use, for files up to 2 GB, and Adobe says files are deleted from its servers afterwards. See <a href=\"{ADOBE_COMPRESS_PDF}\">Adobe’s compress PDF page</a>."),
        ],
        "more_title": "More you can do with a PDF",
        "more": [
            "<strong>Organize…</strong> deletes pages you don’t need to send, before you compress.",
            "<strong>Split Pages</strong> saves one PDF per page, in a “name pages” folder.",
            "<strong>Remove Password</strong> first if the PDF is locked: Compress to… can’t open a password-protected PDF.",
            "<strong>Compress to…</strong> also works on photos, videos and sound files.",
        ],
        "faq": [
            ("How do I make a PDF smaller than 2 MB?", "The same way: type 2 in <strong>At most</strong>. Any size from 0.001 MB works. YummyOrange suggests about half the file’s size to start with."),
            ("What if it can’t get the PDF under 1 MB?", "It tells you the smallest size it managed and saves nothing. Only the pictures in a PDF get smaller, so a PDF that is mostly text and drawings has little to lose. Deleting pages with <strong>Organize…</strong>, or <strong>Split Pages</strong>, helps then."),
            ("Will the text stay sharp and selectable?", "Yes. Compress to… only saves the pictures and scanned pages again; the text and drawings are copied as they are, so text stays text you can select and search."),
            ("Do the pictures lose quality?", "Some, as with any JPEG. YummyOrange starts at 200 DPI and goes lower, down to 36 DPI, only while the copy is still too big, so you get the sharpest copy that fits."),
            ("Is 1 MB 1,000 KB or 1,024 KB?", "YummyOrange counts 1 MB as 1,000,000 bytes. A copy that fits that also fits a website that counts 1 MB as 1,048,576 bytes."),
            ("Is my PDF uploaded?", "No. YummyOrange compresses it on your Mac. Online tools, such as Adobe’s, upload it to their servers."),
            ("Is it free?", f"Yes, free and open source under the MIT licence, with <a href=\"{REPO}\">its code on GitHub</a>."),
        ],
        "related": ["compress-files-on-mac", "edit-pdf-on-mac", "pdf-to-jpg-on-mac"],
    },
    {
        "slug": "pdf-to-jpg-on-mac", "group": "PDF",
        "title": "Convert all PDF pages to JPG on Mac: 3 ways – YummyOrange",
        "desc": "Turn every page of a PDF into its own JPG or PNG on a Mac: drag, press Shift, let go on JPG. Also Preview and Automator, and the resolution you get.",
        "h1": "Convert a PDF to JPG on a Mac, every page",
        "short": "Every page of a PDF as its own JPG or PNG, numbered.",
        "tile": "PDF to JPG",
        "updated": "2026-12-05",
        "figure_alt": "The Convert wheel open under a dragged PDF, the pointer on JPG, with PNG, SVG, DOCX, TXT, Markdown, EPUB, PPTX and XLSX around it.",
        "lede": "To convert every page of a PDF to JPG on a Mac, drag the PDF, press <strong>⇧ Shift</strong> and let go on <strong>JPG</strong> in YummyOrange. Each page becomes its own picture, “name page 1.jpg”, “name page 2.jpg” and so on, next to the PDF. Preview, which comes with the Mac, exports one page at a time; Automator can do every page with a workflow.",
        "how": "convert a PDF to JPG",
        "steps": [
            "Open YummyOrange from the menu bar.",
            "Start dragging the PDF and press <strong>⇧ Shift</strong>. The Convert wheel opens.",
            "Let go on <strong>JPG</strong>, or on <strong>PNG</strong>, which loses nothing but makes bigger files.",
            "Every page is saved beside the PDF as “name page 1.jpg”, “name page 2.jpg” and so on. A one-page PDF gives “name.jpg”.",
        ],
        "ways_title": "Three ways, and when to use each",
        "ways": [
            ("YummyOrange", "Drag, press <strong>⇧ Shift</strong>, let go on <strong>JPG</strong> or <strong>PNG</strong>. Every page at 200 DPI, numbered in order, for one PDF or several at once. Filled-in forms, stamps and highlights are drawn in, as they show on screen."),
            ("Preview", f"Good for one page: click it in the sidebar, choose <strong>File › Export</strong> and set Format to JPEG or PNG. Each export saves one page, so a long PDF takes one export per page. See <a href=\"{APPLE_PREVIEW_CONVERT}\">Apple’s guide to converting files in Preview</a>."),
            ("Automator or Shortcuts", f"Automator, which comes with the Mac, has a <strong>Render PDF Pages as Images</strong> action: every page as a picture, in the format and resolution you choose. The pictures get random names, so the action’s own note suggests adding <strong>Rename Finder Items</strong>. Shortcuts has <strong>Make Image from PDF Page</strong>. See <a href=\"{APPLE_AUTOMATOR}\">Apple’s guide to Automator workflows</a>."),
        ],
        "more_title": "More you can do with a PDF’s pages",
        "more": [
            "<strong>SVG</strong>, on the same wheel, saves each page as a drawing, named the same way.",
            "<strong>Split Pages</strong>, with <strong>⌘ Command</strong>: one PDF per page, in a “name pages” folder.",
            "<strong>Resize…</strong> or <strong>Compress to…</strong> the pictures afterwards, for a website or an upload limit.",
            "<strong>Make PDF</strong> turns pictures back into one PDF: select them, drag, press <strong>⌘ Command</strong>.",
        ],
        "faq": [
            ("What resolution are the pictures?", "200 DPI. A US Letter page becomes 1700 × 2200 pixels, an A4 page about 1653 × 2338. Very large pages stop at 6000 pixels on the long side. The resolution is fixed: use <strong>Resize…</strong> on the pictures for another size."),
            ("JPG or PNG?", "JPG makes smaller files; YummyOrange saves them at 90% quality. PNG loses nothing, so small text and thin lines stay crisp, in bigger files."),
            ("Where do the pictures go? Is there a folder?", "Next to the PDF, with the page number in each name: “report page 1.jpg”, “report page 2.jpg”. There’s no folder, so for a long PDF it helps to put the PDF in a folder of its own first."),
            ("Can I convert several PDFs at once?", "Yes. Select them and drag them together. Every page of each PDF becomes its own picture."),
            ("What about a password-protected PDF?", "Remove the password first: drag the PDF, press <strong>⌘ Command</strong>, let go on <strong>Remove Password</strong> and type it. Then convert the unlocked copy."),
            ("Is it free?", f"Yes, free and open source under the MIT licence, with <a href=\"{REPO}\">its code on GitHub</a>."),
        ],
        "related": ["pdf-to-word-on-mac", "compress-pdf-to-1mb-on-mac", "edit-pdf-on-mac"],
    },
    {
        "slug": "convert-files-on-mac", "group": "Converting",
        "title": "Free file converter for Mac: image, video, PDF – YummyOrange",
        "desc": "Convert images, video, audio, PDFs, documents, ebooks and subtitles on your Mac: drag a file, press Shift, let go on a format. Free, open source, offline.",
        "h1": "Convert any file on your Mac",
        "short": "Every format YummyOrange converts between, in one place.",
        "lede": "YummyOrange converts images, video, audio, PDFs, documents, ebooks, slides, spreadsheets and subtitles on your Mac. Drag a file, press <strong>⇧ Shift</strong> and drop it on the format you want; the new file is saved next to the original, which is never changed. It’s free and open source, and nothing is uploaded.",
        "how": "convert a file",
        "steps": [
            "Open YummyOrange from the menu bar.",
            "Start dragging one file, or several, and press <strong>⇧ Shift</strong>. The Convert wheel shows the formats your files can become.",
            "Let go on a format. The new files are saved next to the originals as “name.ext” (or “name 2.ext” if that name is taken).",
        ],
        "table": [
            ("Images", "JPG, PNG, HEIC, WebP, TIFF, AVIF, GIF, BMP, PDF, PPTX"),
            ("Video", "MP4, MOV, MKV, WebM, AVI, WMV, GIF, MP3, M4A, WMA"),
            ("Audio", "MP3, M4A, WAV, FLAC, OGG, Opus, AIFF, WMA"),
            ("PDF", "PNG, JPG, SVG, DOCX, TXT, Markdown, EPUB, PPTX, XLSX"),
            ("Documents (DOCX, DOC, RTF, HTML, TXT, Markdown, ODT)", "PDF, each other, EPUB"),
            ("EPUB and Pages", "PDF, DOCX, TXT, Markdown, HTML, RTF, EPUB"),
            ("PowerPoint (PPTX, PPT)", "PDF, PNG, JPG, PPTX"),
            ("Spreadsheets (XLSX, XLS, ODS, CSV, TSV)", "Each other, PDF"),
            ("Subtitles", "SRT ↔ VTT, TXT"),
            ("Folders and mixed selections", "ZIP, TAR, GZIP"),
            ("Links from YouTube, X, Instagram, TikTok, Threads", "MP4, MP3, M4A, WAV"),
        ],
        "faq": [
            ("Can I convert many files at once?", "Yes. Select them and drag them together. For a mix of kinds, the wheel offers the formats every file can reach."),
            ("Do I need to install anything else?", "No. Audio and video use ffmpeg; if your Mac doesn’t have it, YummyOrange downloads its own copy from yummyorange.com once (about 12 MB). Saving pictures as WebP works the same way."),
            ("Does it work offline?", "Yes, everything except downloads from links runs on your Mac with no internet."),
        ],
        "related": ["heic-to-jpg-on-mac", "convert-video-to-mp4-on-mac", "pdf-to-word-on-mac", "best-free-file-converter-for-mac"],
    },
    {
        "slug": "heic-to-jpg-on-mac", "group": "Converting",
        "title": "Convert HEIC to JPG on Mac: 4 free ways – YummyOrange",
        "desc": "Turn iPhone HEIC photos into JPG on a Mac for free: in one drag with YummyOrange, or with Finder, Preview or Photos. The steps for each, and which to use.",
        "h1": "Convert HEIC photos to JPG on a Mac",
        "short": "iPhone photos to JPG, PNG, WebP or PDF, many at once.",
        "updated": "2026-12-05",
        "lede": "To convert HEIC to JPG on a Mac, drag the photos, press <strong>⇧ Shift</strong> and let go on <strong>JPG</strong> in YummyOrange, or use Finder, Preview or Photos, which come with macOS. All four are free and nothing is uploaded. <strong>HEIC</strong> is the format iPhones save photos in to save space; many Windows PCs, websites and apps can’t open it, so JPG is the safe choice for sharing.",
        "figure_alt": "The Convert wheel open under a dragged photo, the pointer on JPG, with PNG, WebP, TIFF, AVIF, GIF, BMP, PDF and PPTX around it.",
        "how": "convert HEIC to JPG",
        "steps": [
            "Open YummyOrange from the menu bar.",
            "Select the HEIC photos in Finder and start dragging them. Press <strong>⇧ Shift</strong>.",
            "Let go on <strong>JPG</strong>. A JPG copy of each photo is saved beside it; the HEIC files stay as they were.",
        ],
        "ways_title": "Four free ways, and when to use each",
        "ways": [
            ("YummyOrange", "Drag, press <strong>⇧ Shift</strong>, let go on <strong>JPG</strong>. The same gesture for one photo or many, from Finder or the desktop. Also makes PNG, WebP, AVIF, TIFF, GIF, BMP or PDF, and can compress to a size in MB."),
            ("Finder", f"Select the photos, Control-click, choose <strong>Quick Actions › Convert Image</strong>, then pick JPEG and a size. Built into macOS Monterey and later. See <a href=\"{APPLE_CONVERT_IMAGE}\">Apple’s guide to Finder quick actions</a>."),
            ("Preview", "Open the photo, choose <strong>File › Export</strong>, set Format to JPEG and pick the quality. Good for one photo when you want to set the quality yourself."),
            ("Photos", "Select the photos in your library, choose <strong>File › Export › Export Photos</strong> and set Photo Kind to JPEG. Good when the photos are only in Photos, not in a folder."),
        ],
        "more_title": "More you can do with photos",
        "more": [
            "Convert to <strong>PNG</strong>, <strong>WebP</strong>, <strong>TIFF</strong>, <strong>AVIF</strong>, <strong>GIF</strong>, <strong>BMP</strong> or <strong>PDF</strong>, or <strong>PPTX</strong> with one slide each.",
            "With <strong>⌘ Command</strong>: <strong>Compress</strong> or <strong>Compress to…</strong> a size in MB, <strong>Resize…</strong>, <strong>Half Size</strong>, <strong>Crop…</strong>, <strong>Rotate 90°</strong>.",
            "<strong>Strip Metadata</strong> saves a copy without camera and location details.",
            "<strong>Make PDF</strong> or <strong>Collage</strong> from several photos; <strong>Add Background…</strong> puts a photo on a wallpaper, gradient or colour.",
        ],
        "faq": [
            ("Can I convert a whole batch?", "Yes. Select all the photos and drag them together; each gets its own JPG."),
            ("Does converting HEIC to JPG lose quality?", "A little, because JPG is a lossy format; YummyOrange saves it at 85% quality. For no loss at all, choose PNG or TIFF, which make much bigger files."),
            ("Are the date, camera details and location kept?", "Yes. The JPG keeps the photo’s date, camera details (EXIF) and location (GPS). To share a photo without them, for example one taken at home, drag it, press <strong>⌘ Command</strong> and let go on <strong>Strip Metadata</strong>. See <a href=\"remove-metadata-on-mac\">removing location and metadata</a>."),
            ("How do I stop my iPhone taking HEIC photos?", f"On the iPhone, open Settings › Camera › Formats and choose <strong>Most Compatible</strong>. New photos are then JPEG, and take more space. See <a href=\"{APPLE_HEIF}\">Apple’s guide to HEIF and HEVC</a>."),
            ("Are the originals kept?", "Yes. YummyOrange never changes the file you drop; the JPG is a new file next to it."),
            ("Is it free?", f"Yes, free and open source under the MIT licence, with <a href=\"{REPO}\">its code on GitHub</a>."),
        ],
        "related": ["remove-metadata-on-mac", "best-free-file-converter-for-mac", "convert-files-on-mac"],
    },
    {
        "slug": "remove-metadata-on-mac", "group": "Converting",
        "title": "Remove location from photos and videos on Mac – YummyOrange",
        "desc": "Remove the location, date and camera details from photos, videos and PDFs on a Mac before you share them: in one drag, or with Photos, Preview or exiftool.",
        "h1": "Remove location and metadata on a Mac",
        "short": "Copies of photos, videos and PDFs with no location or camera details.",
        "tile": "Remove metadata",
        "updated": "2026-12-05",
        "figure_alt": "The Tools wheel open under a dragged photo, the pointer on Strip Metadata, with Compress, Resize, Crop, Redact and the other image tools around it.",
        "lede": "To remove the location and other metadata from a photo or video on a Mac, drag it, press <strong>⌘ Command</strong> and let go on <strong>Strip Metadata</strong> in YummyOrange. A clean copy is saved beside the original; a video is copied without re-encoding, so it looks exactly the same. <strong>Metadata</strong> is what a file stores besides the picture: where and when it was taken, the camera, a PDF’s author.",
        "how": "remove metadata from a photo or video",
        "steps": [
            "Open YummyOrange from the menu bar.",
            "Select the photos (or the videos, or the PDFs) in Finder, start dragging them and press <strong>⌘ Command</strong>. The Tools wheel opens.",
            "Let go on <strong>Strip Metadata</strong>.",
            "A clean copy of each file, such as “IMG_0412 clean.heic”, is saved beside it. The original keeps its details.",
        ],
        "ways_title": "Ways to remove location and metadata on a Mac",
        "ways": [
            ("YummyOrange Strip Metadata", "One drag for photos, videos, sound files and PDFs, many at once. A photo’s copy has no location, date taken, camera or other EXIF, IPTC and XMP details. Video and sound are copied as they are, without re-encoding; a data track some cameras use for GPS is kept."),
            ("Photos", f"For pictures in your library: select them and choose <strong>Image › Location › Hide Location</strong>; the Info window shows the location. Photos › Settings › General has an option to include location information when you share or export. See <a href=\"{APPLE_PHOTOS_LOCATION}\">Apple’s guide to location metadata in Photos</a> and <a href=\"{APPLE_PHOTOS_SETTINGS}\">Photos settings</a>."),
            ("iPhone share sheet", f"When you share from an iPhone or iPad, tap the Share button, then <strong>Options</strong>, and turn off <strong>Location</strong>. “Location Not Included” then shows above Options. See <a href=\"{APPLE_PHOTOS_LOCATION}\">Apple’s guide</a>."),
            ("Preview", f"For one photo: choose <strong>Tools › Show Location Info</strong> to see where it was taken, then click <strong>Remove Location Info</strong> in the GPS section. Duplicate the photo first if you want to keep one with its location. See <a href=\"{APPLE_PREVIEW_LOCATION}\">Apple’s guide to a photo’s location in Preview</a>."),
            ("exiftool", f"For Terminal users: <code>exiftool -all= photo.jpg</code> deletes a photo’s metadata without re-encoding the picture, and keeps the original as “photo.jpg_original”. For MOV and MP4, <a href=\"{EXIFTOOL}\">ExifTool’s site</a> says it removes most top-level metadata, not all."),
        ],
        "more_title": "More to check before you share",
        "more": [
            "<strong>Redact…</strong> covers faces, names or numbers in a photo with black, blur or pixelate; in a video, for a time range.",
            "<strong>Crop…</strong> cuts away the edges of a photo or video.",
            "<strong>Add Password</strong> locks a PDF before you send it.",
        ],
        "faq": [
            ("Does it remove the location from photos?", "Yes. The clean copy has no GPS location and none of the other EXIF, TIFF, IPTC or XMP details: no date taken, camera or lens. Only the picture is saved, turned upright."),
            ("Can I remove metadata from a video without losing quality?", "Yes. Strip Metadata copies the video and sound as they are, without re-encoding, and drops the file’s tags, such as location and date, and its chapters. The copy keeps the format: “clip clean.mov”. Every track is kept, subtitle and data tracks too, and some action cameras and drones record their GPS in a data track; check those videos with exiftool before you share them."),
            ("Does a photo lose quality?", "A JPEG or HEIC is saved again at 95% quality, so it changes slightly; a PNG or TIFF loses nothing. Camera RAW and WebP photos come out as PNG."),
            ("What does it remove from a PDF?", "Its title, author, subject, keywords and the app it came from, and the names and dates on comments. The pages, links and bookmarks stay."),
            ("Does converting or compressing remove the location?", "No. Converting a photo to JPG, PNG or HEIC, and Compress, Half Size and Rotate, keep its date, camera details and location. Only Strip Metadata removes them."),
            ("Can I clean many files at once?", "Yes, one kind at a time: all photos, all videos or all PDFs. Select them and drag them together; each gets its own clean copy."),
            ("Is it free?", f"Yes, free and open source under the MIT licence, with <a href=\"{REPO}\">its code on GitHub</a>."),
        ],
        "related": ["heic-to-jpg-on-mac", "blur-part-of-video-on-mac", "convert-files-on-mac"],
    },
    {
        "slug": "mov-to-mp4-on-mac", "group": "Video and audio",
        "title": "Convert MOV to MP4 on Mac for free: 3 ways – YummyOrange",
        "desc": "Turn MOV screen recordings and iPhone videos into MP4 on a Mac: drag, press Shift, let go on MP4. When renaming the file works, when it doesn’t, and iMovie.",
        "h1": "Convert MOV to MP4 on a Mac",
        "short": "Screen recordings and iPhone videos to MP4, GIF or MP3.",
        "updated": "2026-12-05",
        "lede": "To convert a MOV to MP4 on a Mac, drag it, press <strong>⇧ Shift</strong> and let go on <strong>MP4</strong> in YummyOrange. You get an H.264 MP4, the kind of video almost every phone, PC and website plays, saved next to the original. Apple’s own ways are renaming the file, which only works for H.264 videos, and exporting from iMovie. <strong>MOV</strong> is Apple’s QuickTime format; iPhones and Mac screen recordings save video as MOV.",
        "figure_alt": "The Convert wheel open under a dragged video, the pointer on MP4, with MKV, WebM, AVI, WMV, GIF, MP3, M4A and WMA around it.",
        "how": "convert MOV to MP4",
        "steps": [
            "Open YummyOrange from the menu bar.",
            "Start dragging the video and press <strong>⇧ Shift</strong>.",
            "Let go on <strong>MP4</strong>. “name.mp4” is saved beside the original.",
        ],
        "ways_title": "Three ways, and when to use each",
        "ways": [
            ("YummyOrange", "Drag, press <strong>⇧ Shift</strong>, let go on <strong>MP4</strong>. Converts MOVs, including iPhone videos in HEVC (H.265), to H.264 video with AAC sound on the Mac’s own video encoder. Several videos at once."),
            ("Rename to .mp4", f"Apple’s quick way: if <strong>File › Get Info</strong> lists H.264 among the codecs, change the extension to .mp4. Nothing is re-encoded, so it’s instant, but it doesn’t work for HEVC videos. See <a href=\"{APPLE_MOV_MP4}\">Apple’s guide to converting MOV to MP4</a>."),
            ("iMovie", "Add the clip to a new movie, then choose <strong>Share › Export File</strong>. Lets you lower the resolution, for example from 4K to 1080p, and the quality to make the file smaller, in more steps."),
        ],
        "more_title": "More you can do with a video",
        "more": [
            "Convert to <strong>MKV</strong>, <strong>WebM</strong>, <strong>AVI</strong>, <strong>WMV</strong>, <strong>GIF</strong>, or just its sound as <strong>MP3</strong>, <strong>M4A</strong> or <strong>WMA</strong>.",
            "With <strong>⌘ Command</strong>: <strong>Compress</strong> or <strong>Compress to…</strong> a size, <strong>Trim…</strong>, <strong>Split…</strong>, <strong>Crop…</strong>, <strong>Speed…</strong>, <strong>Mute</strong>, <strong>Extract Audio</strong>, <strong>Snapshot…</strong> of a frame.",
            "<strong>Merge</strong> two or more videos into one file.",
        ],
        "faq": [
            ("Can I just rename .mov to .mp4?", f"Only when the video is H.264. <a href=\"{APPLE_MOV_MP4}\">Apple’s guide</a> says to check the codec in Get Info first. iPhone videos are often HEVC (H.265), and those need a real conversion. To have an iPhone record H.264 instead, choose Most Compatible in Settings › Camera › Formats; see <a href=\"{APPLE_HEIF}\">Apple’s guide to HEIF and HEVC</a>."),
            ("Why won’t my MOV play on Windows, or upload to a website?", "Usually because it’s HEVC, which many Windows PCs and websites can’t play. An H.264 MP4 fixes that. YummyOrange also puts the MP4’s index at the start of the file, so it can start playing online before it has fully loaded. More in <a href=\"iphone-video-wont-play-on-windows\">why iPhone videos won’t play on Windows</a>."),
            ("Does converting lose quality?", "A little, as with any re-encoding. If the MOV is already H.264, renaming it keeps the video exactly as it is."),
            ("Do I need ffmpeg?", "YummyOrange uses ffmpeg for video. If your Mac doesn’t have it, YummyOrange downloads its own copy from yummyorange.com once (about 12 MB) and uses that."),
            ("Is the original changed?", "No. The MP4 is a new file next to the MOV."),
            ("Is it free?", f"Yes, free and open source under the MIT licence, with <a href=\"{REPO}\">its code on GitHub</a>."),
        ],
        "related": ["iphone-video-wont-play-on-windows", "convert-video-to-mp4-on-mac", "trim-video-on-mac"],
    },
    {
        "slug": "iphone-video-wont-play-on-windows", "group": "Video and audio",
        "title": "iPhone video won’t play on Windows: the fix – YummyOrange",
        "desc": "Why iPhone videos won’t play on Windows (they’re HEVC) and the fixes: make an H.264 MP4 on a Mac, change an iPhone setting, or add Microsoft’s extension.",
        "h1": "Fix iPhone videos that won’t play on Windows",
        "short": "Why it happens, and how to make an MP4 a Windows PC plays.",
        "tile": "iPhone video on Windows",
        "updated": "2026-12-05",
        "figure_alt": "The Convert wheel open under a dragged iPhone video, the pointer on MP4, with MKV, WebM, AVI, WMV, GIF, MP3, M4A and WMA around it.",
        "lede": f"An iPhone video won’t play on Windows when it’s HEVC (H.265): Windows needs Microsoft’s HEVC Video Extensions, sold separately, to play it. To fix it on a Mac, drag the video, press <strong>⇧ Shift</strong> and let go on <strong>MP4</strong> in YummyOrange: you get an H.264 MP4, a format Windows 11 plays out of the box. <strong>HEVC</strong> is the space-saving video format iPhones record in when Settings › Camera › Formats is set to High Efficiency.",
        "how": "convert an iPhone video for Windows",
        "steps": [
            "Open YummyOrange from the menu bar.",
            "Start dragging the iPhone video (a .mov file) from Finder or the desktop and press <strong>⇧ Shift</strong>. A video that’s only in Photos: drag it to the desktop first.",
            "Let go on <strong>MP4</strong>. “name.mp4” is saved beside the original, which stays as it was.",
            "Copy the MP4 to the Windows PC. It’s H.264 video with AAC sound, which Windows 11 plays without any extension.",
        ],
        "ways_title": "Ways to fix it, and when to use each",
        "ways": [
            ("Change the iPhone setting", f"On the iPhone, choose <strong>Settings › Camera › Formats › Most Compatible</strong>. New videos are then H.264, and take more space. Videos you’ve already taken stay HEVC. See <a href=\"{APPLE_HEIF}\">Apple’s guide to HEIF and HEVC</a>."),
            ("Import to the PC over USB", f"Install Apple Devices on the PC, connect the iPhone with a USB cable and import in Microsoft’s Photos app; see <a href=\"{APPLE_TRANSFER}\">Apple’s guide to transferring to a PC</a>. Apple says HEVC videos “might be converted” to H.264 on the way, unless <strong>Settings › Apps › Photos</strong> is set to Keep Originals."),
            ("QuickTime Player", f"Open the video and choose <strong>File › Export As</strong> and a size; for 4K or 1080p, set the menu to <strong>Greater Compatibility</strong> (H.264). It saves a .mov, which <a href=\"{APPLE_MOV_MP4}\">Apple says you can rename to .mp4</a> once it’s H.264. See <a href=\"{APPLE_QT_EXPORT}\">Apple’s guide to exporting in QuickTime Player</a>."),
            ("Encode Selected Video Files", f"Built into macOS: Control-click the video in Finder, choose <strong>Services › Encode Selected Video Files</strong> and pick an H.264 setting, from 480p to 4K. See <a href=\"{APPLE_ENCODE_FINDER}\">Apple’s automation tips</a>."),
            ("YummyOrange", "Drag, press <strong>⇧ Shift</strong>, let go on <strong>MP4</strong>. Re-encodes the video to H.264 with AAC sound on the Mac’s own video encoder, at its own resolution, straight to an MP4. One video or many at once."),
        ],
        "more_title": "More you can do with an iPhone video",
        "more": [
            "<strong>Compress</strong> makes a smaller MP4, at most 1080p; <strong>Compress to…</strong> fits it to a size in MB, for an email limit.",
            "<strong>Trim…</strong>, <strong>Split…</strong>, <strong>Crop…</strong>, <strong>Speed…</strong> and <strong>Mute</strong>, with <strong>⌘ Command</strong>.",
            "Just the sound as <strong>MP3</strong> or <strong>M4A</strong>, from the same <strong>⇧ Shift</strong> wheel.",
        ],
        "faq": [
            ("Why won’t my iPhone video play on Windows?", f"If it’s HEVC (H.265), the format iPhones record in on the High Efficiency setting, Windows needs an extension to play it: <a href=\"{MS_CODECS}\">Microsoft’s list of formats Windows 11 plays out of the box</a> has H.264 but not HEVC. To check on a Mac, select the video, choose <strong>File › Get Info</strong> and look at the codecs under More Info."),
            ("Will the MP4 play on Windows without installing anything?", f"It’s H.264 video with AAC sound, and Microsoft lists both among the formats <a href=\"{MS_CODECS}\">Windows 11 supports out of the box</a>."),
            ("Can I make Windows play HEVC instead?", f"Yes: install Microsoft’s <a href=\"{MS_HEVC}\">HEVC Video Extensions</a> from the Microsoft Store, $0.99 in the US store in December 2026. That fixes your own PC, not the PCs of people you send videos to."),
            ("Does converting lose quality, or make the file bigger?", f"It re-encodes, so it loses a little quality, at the same resolution. Apple says HEVC takes less space than H.264 for the same quality, so the MP4 can be bigger than the original. To make it smaller, drag it, press <strong>⌘ Command</strong> and let go on <strong>Compress to…</strong>."),
            ("How do I stop my iPhone recording HEVC?", f"On the iPhone, choose Settings › Camera › Formats › <strong>Most Compatible</strong>. Apple says new photos and videos are then JPEG and H.264. See <a href=\"{APPLE_HEIF}\">Apple’s guide to HEIF and HEVC</a>."),
            ("Is it free?", f"Yes, free and open source under the MIT licence, with <a href=\"{REPO}\">its code on GitHub</a>."),
        ],
        "related": ["mov-to-mp4-on-mac", "convert-video-to-mp4-on-mac", "compress-video-for-email-on-mac"],
    },
    {
        "slug": "convert-video-to-mp4-on-mac", "group": "Video and audio",
        "title": "Convert MKV, WebM, AVI to MP4 on Mac for free – YummyOrange",
        "desc": "Turn MKV, WebM, AVI, WMV and FLV videos into MP4 on a Mac: drag, press Shift, let go on MP4. Free, nothing uploaded. How VLC and HandBrake compare.",
        "h1": "Convert MKV, WebM or AVI to MP4 on a Mac",
        "short": "MKV, WebM, AVI, WMV, FLV and more to an H.264 MP4.",
        "tile": "Video to MP4",
        "updated": "2026-12-05",
        "figure_alt": "The Convert wheel open under a dragged MKV video, the pointer on MP4, with MOV, WebM, AVI, WMV, GIF, MP3, M4A and WMA around it.",
        "lede": "To convert MKV, WebM or AVI to MP4 on a Mac, drag the video, press <strong>⇧ Shift</strong> and let go on <strong>MP4</strong> in YummyOrange. You get an H.264 MP4 with AAC sound, at the video’s own resolution, saved next to the original. QuickTime Player, which comes with the Mac, doesn’t open MKV or WebM files; VLC and HandBrake, both free, convert them too.",
        "how": "convert a video to MP4",
        "steps": [
            "Open YummyOrange from the menu bar.",
            "Start dragging the video, or several, and press <strong>⇧ Shift</strong>.",
            "Let go on <strong>MP4</strong>. “name.mp4” is saved beside each original, which stays as it was.",
        ],
        "ways_title": "Ways to convert to MP4 on a Mac",
        "ways": [
            ("QuickTime Player", f"Comes with the Mac, but doesn’t open MKV or WebM files, so it can’t convert them. <a href=\"{APPLE_MEDIA_WONT_PLAY}\">Apple’s advice</a> for a format your Mac doesn’t play is to find an app that does."),
            ("VLC", f"Free and open source, and plays most video files. Choose <strong>File › Convert / Stream…</strong>, drop the video in, pick the profile <strong>Video - H.264 + MP3 (MP4)</strong>, then <strong>Save as File</strong> and <strong>Go!</strong>. <strong>Customize…</strong> can keep the original video track or overlay subtitles. See <a href=\"{VLC_CONVERT}\">VideoLAN’s guide to converting a file</a>."),
            ("HandBrake", f"Free and open source, made for converting video. Open the video, pick a preset and save as MP4, MKV or WebM. Settings for quality, cropping and scaling, subtitles, and a queue for batches. More choices, more steps. See <a href=\"{HANDBRAKE_FEATURES}\">HandBrake’s features</a>."),
            ("YummyOrange", "Drag, press <strong>⇧ Shift</strong>, let go on <strong>MP4</strong>. Re-encodes to H.264 with AAC sound on the Mac’s own video encoder, at the video’s own size. No settings to choose; several videos at once."),
        ],
        "more_title": "More a video can become",
        "more": [
            "<strong>MOV</strong> or <strong>MKV</strong>: H.264 video with AAC sound, like the MP4.",
            "<strong>WebM</strong>: VP9 video with Opus sound, for the web.",
            "<strong>AVI</strong> (MPEG-4 video with MP3 sound) or <strong>WMV</strong> (Windows Media Video with WMA sound), for old players.",
            "<strong>GIF</strong>: 12 frames a second, up to 720 pixels wide. Or just the sound as <strong>MP3</strong>, <strong>M4A</strong> or <strong>WMA</strong>.",
            "With <strong>⌘ Command</strong>: <strong>Compress</strong>, <strong>Compress to…</strong>, <strong>Trim…</strong>, <strong>Split…</strong>; <strong>Merge</strong> for several videos.",
        ],
        "faq": [
            ("Which videos can it turn into MP4?", "MKV, WebM, AVI, WMV, FLV, MPG, M4V, 3GP, MOV and VOB, and MPEG transport streams (TS, MTS, M2TS). An AV1 video needs a Mac with M3 or later, or a full ffmpeg installed (for example with Homebrew)."),
            ("Does it re-encode, or just change the container?", f"It re-encodes every time: the picture to H.264, the sound to AAC, even when the MKV already holds H.264. That takes longer and loses a little quality. To only change the container, instantly and with no loss, use ffmpeg’s <a href=\"{FFMPEG_STREAMCOPY}\">stream copy</a> or VLC’s Keep original video track."),
            ("Are subtitles and extra audio tracks kept?", "No. The MP4 gets the first video and the first audio track; subtitles and other languages in an MKV are left out. HandBrake and VLC can carry subtitles over."),
            ("Are the resolution and frame rate kept?", "Yes. YummyOrange doesn’t scale the picture or set a frame rate of its own. To make the file smaller, drag it, press <strong>⌘ Command</strong> and let go on <strong>Compress</strong>, which also caps it at 1080p, or <strong>Compress to…</strong> a size in MB."),
            ("Do I need ffmpeg?", "YummyOrange uses ffmpeg for video. If your Mac doesn’t have it, YummyOrange downloads its own copy from yummyorange.com once (about 12 MB) and uses that."),
            ("Is it free?", f"Yes, free and open source under the MIT licence, with <a href=\"{REPO}\">its code on GitHub</a>."),
        ],
        "related": ["mov-to-mp4-on-mac", "iphone-video-wont-play-on-windows", "compress-files-on-mac"],
    },
    {
        "slug": "compress-files-on-mac", "group": "Video and audio",
        "title": "Compress PDFs, photos and videos on Mac for free – YummyOrange",
        "desc": "Make PDFs, images, videos and audio smaller on your Mac, or shrink them to a size in MB for an email limit. Drag, press Command, drop on Compress. Free and open source.",
        "h1": "Compress files on a Mac",
        "short": "Smaller PDFs, photos, videos and sounds, or a target size in MB.",
        "lede": "Drag a file, press <strong>⌘ Command</strong> and let go on <strong>Compress</strong>, or on <strong>Compress to…</strong> to hit a size in MB, such as an email attachment limit. YummyOrange saves the smaller copy next to the original, on your Mac, for free.",
        "how": "compress a file",
        "steps": [
            "Open YummyOrange from the menu bar.",
            "Start dragging a PDF, image, video or sound file and press <strong>⌘ Command</strong>. The Tools wheel opens.",
            "Let go on <strong>Compress</strong>, or on <strong>Compress to…</strong> and type the size you need.",
            "The smaller copy is saved beside the original, which stays as it was.",
        ],
        "more_title": "What can be compressed",
        "more": [
            "<strong>PDFs</strong>: Compress and Compress to….",
            "<strong>Images</strong>: Compress, Compress to…, Half Size and Resize….",
            "<strong>Video and audio</strong>: Compress and Compress to….",
            "<strong>Folders</strong> and groups of files: ZIP, TAR or GZIP from the ⇧ Shift wheel, or Zip from the ⌥ Option wheel.",
        ],
        "faq": [
            ("Can it make a file fit an email limit?", "Yes. Compress to… asks for a size in MB and makes the copy fit it. There are guides for <a href=\"compress-video-for-email-on-mac\">a video too large to email</a>, <a href=\"compress-video-for-discord-on-mac\">a video for Discord</a> and <a href=\"compress-pdf-to-1mb-on-mac\">a PDF under 1 MB</a>."),
            ("Is anything uploaded?", "No. Compression happens on your Mac."),
            ("Is it free?", "Yes, free and open source under the MIT licence."),
        ],
        "related": ["compress-video-for-email-on-mac", "compress-pdf-to-1mb-on-mac", "reduce-screen-recording-size-on-mac"],
    },
    {
        "slug": "compress-video-for-email-on-mac", "group": "Video and audio",
        "title": "Video too large to email on Mac? 5 ways – YummyOrange",
        "desc": "Email a video that’s too big from a Mac: send it with Mail Drop or a link, or make a copy under the limit. Gmail, Outlook, iCloud and Yahoo limits.",
        "h1": "Email a video that’s too large on a Mac",
        "short": "Mail Drop, a link, or a copy that fits the limit in MB.",
        "tile": "Video for email",
        "updated": "2026-12-05",
        "figure_alt": "The Tools wheel open under a dragged video, the pointer on Compress To, with Compress, Trim, Split, Mute and the other video tools around it.",
        "lede": "To email a video that’s too large on a Mac, send a link instead, with Mail Drop or iCloud Drive, or make a smaller copy that fits the limit. In YummyOrange, drag the video, press <strong>⌘ Command</strong>, let go on <strong>Compress to…</strong> and type a size in MB; the copy is never bigger than that. <strong>Mail Drop</strong> is Apple Mail’s way round the limit: it puts the video in iCloud for 30 days, and the recipient downloads it from there.",
        "how": "make a video small enough to email",
        "steps": [
            "Open YummyOrange from the menu bar.",
            "Start dragging the video and press <strong>⌘ Command</strong>. The Tools wheel opens.",
            "Let go on <strong>Compress to…</strong> and type the most the video may take up, in MB: a little under your email’s limit, such as 20 for 25 MB.",
            "Click <strong>Compress</strong>. “name compressed.mp4” is saved beside the original, never bigger than the size you typed.",
            "Attach the new file to your email.",
        ],
        "table_title": "Email attachment limits in December 2026", "table_html": True,
        "table_head": ("Email", "Most it takes"),
        "table": [
            (f"<a href=\"{GMAIL_LIMITS}\">Gmail</a> (personal)", "25 MB of attachments; over that, Gmail adds a Google Drive link instead"),
            (f"<a href=\"{OUTLOOK_LIMITS}\">Outlook.com</a>", "25 MB of attached files; up to 2 GB shared from OneDrive"),
            (f"<a href=\"{ICLOUD_MAIL_LIMITS}\">iCloud Mail</a>", "20 MB per message; up to 5 GB with Mail Drop"),
            (f"<a href=\"{YAHOO_LIMITS}\">Yahoo Mail</a>", "25 MB for all the attachments in a message"),
            (f"<a href=\"{MAIL_DROP_LIMITS}\">Mail Drop</a>", "5 GB, kept in iCloud for 30 days; Apple Mail, signed in to your Apple Account"),
        ],
        "ways_title": "Five ways, and when to use each",
        "ways": [
            ("Mail Drop", f"In Apple Mail, attach the video and click Send. With iCloud Mail, Mail uses Mail Drop by itself; with other accounts it asks. Up to 5 GB with nothing to shrink, but the video stays in iCloud for 30 days only, and you must be signed in to your Apple Account. See <a href=\"{APPLE_MAIL_DROP}\">Apple’s guide to Mail Drop</a>."),
            ("A shared link", f"Put the video in iCloud Drive, click Share, choose <strong>Share a Link</strong> and paste the link into the email. Keeps full quality and works from any email app; see <a href=\"{APPLE_ICLOUD_SHARE}\">Apple’s guide to sharing from iCloud Drive</a>. Gmail does the same with Google Drive when a file is over 25 MB."),
            ("QuickTime Player", f"Open the video, choose <strong>File › Export As › 720p</strong> or <strong>480p</strong>. Makes an H.264 .mov at most 1280 × 720 or 640 × 480, but you pick a resolution, not a size in MB, so check the size in Finder afterwards. See <a href=\"{APPLE_QT_EXPORT}\">Apple’s guide to exporting in QuickTime Player</a>."),
            ("Finder", f"Control-click the video and choose <strong>Services › Encode Selected Video Files</strong>, then a smaller setting from the Setting menu. HEVC gives smaller files than H.264 at the same quality, says Apple, though some Windows PCs can’t play it. See <a href=\"{APPLE_ENCODE_FINDER}\">Apple’s automation tips</a> and <a href=\"{APPLE_HEIF}\">Apple on HEVC</a>."),
            ("YummyOrange", "Drag, press <strong>⌘ Command</strong>, let go on <strong>Compress to…</strong> and type the size in MB. Every try is measured, and only a copy at or under that size is saved. Several videos at once, each made to fit."),
        ],
        "more_title": "More ways to shrink a video",
        "more": [
            "<strong>Compress</strong> makes a smaller MP4 with no size to aim for: at most 1080p, sound at 128 kb/s or less.",
            "<strong>Trim…</strong> cuts the start and end. A shorter video fits the same size at a better quality.",
            "<strong>Split…</strong> cuts a long video into parts, one per email.",
            "<strong>Mute</strong> drops the sound; <strong>Strip Metadata</strong> saves a copy without the file’s metadata.",
        ],
        "faq": [
            ("What is the largest video I can email?", f"In December 2026, 25 MB in <a href=\"{GMAIL_LIMITS}\">Gmail</a>, <a href=\"{OUTLOOK_LIMITS}\">Outlook.com</a> and <a href=\"{YAHOO_LIMITS}\">Yahoo Mail</a>, and 20 MB in <a href=\"{ICLOUD_MAIL_LIMITS}\">iCloud Mail</a>, for everything attached to one message. <a href=\"{MAIL_DROP_LIMITS}\">Apple notes</a> the recipient’s email may take less, so aim a little under."),
            ("Why does Mail offer Mail Drop?", f"Because the message is bigger than your email provider allows. Mail Drop sends the video through iCloud instead, up to 5 GB, and keeps it for 30 days. It doesn’t count against your iCloud storage. See <a href=\"{APPLE_MAIL_DROP}\">Apple’s guide</a>."),
            ("Will the compressed video look worse?", "It depends on the size and the length. Compress to… gives the picture what the size allows for each second, so a long video in a few MB looks softer. The frame is made smaller only when the size is too small for it, and the frame rate stays. Trim it first to give each second more."),
            ("What if it can’t get small enough?", "YummyOrange says “Couldn’t get this below 20 MB” and how small it got, and saves nothing. Trim it, use <strong>Split…</strong> to send it in parts, or send a link."),
            ("Can I compress several videos for one email?", "Yes. Drag them together and let go on <strong>Compress to…</strong>: each one is made no bigger than the size you type. For one email, divide the limit between them, for example 6 MB each for three videos and a 20 MB aim."),
            ("Is the original changed, or uploaded?", "Neither. The compressed copy is a new file next to the original, made on your Mac."),
            ("Is it free?", f"Yes, free and open source under the MIT licence, with <a href=\"{REPO}\">its code on GitHub</a>."),
        ],
        "related": ["compress-video-for-discord-on-mac", "reduce-screen-recording-size-on-mac", "compress-files-on-mac"],
    },
    {
        "slug": "compress-video-for-discord-on-mac", "group": "Video and audio",
        "title": "Compress video for Discord on Mac (20 MB) – YummyOrange",
        "desc": "Discord file too large? Make a video fit Discord’s 20 MB upload limit on a Mac: type 19 in Compress to… for an MP4 under it. Nitro and links too.",
        "h1": "Compress a video for Discord on a Mac",
        "short": "An MP4 under Discord’s upload limit, without uploading it anywhere.",
        "tile": "Video for Discord",
        "updated": "2026-12-05",
        "figure_alt": "The Tools wheel open under a dragged video clip, the pointer on Compress To, with Compress, Trim, Split and the other video tools around it.",
        "lede": "To make a video small enough for Discord on a Mac, drag it, press <strong>⌘ Command</strong>, let go on <strong>Compress to…</strong> in YummyOrange and type 19. You get an MP4 under Discord’s 20 MB limit, made on your Mac. In December 2026, Discord allows 20MB per file without Nitro, 50MB with Nitro Basic and up to 1GB with Nitro.",
        "how": "compress a video for Discord",
        "steps": [
            "Open YummyOrange from the menu bar.",
            "Start dragging the video and press <strong>⌘ Command</strong>.",
            "Let go on <strong>Compress to…</strong> and type <strong>19</strong> (or 49 with Nitro Basic). Click <strong>Compress</strong>.",
            "“name compressed.mp4” is saved beside the original. Drag it into Discord.",
        ],
        "ways_title": "Five ways, and when to use each",
        "ways": [
            ("QuickTime Player", f"<strong>File › Export As › 720p</strong> or <strong>480p</strong> makes a smaller .mov (<a href=\"{APPLE_QT_EXPORT}\">Apple’s guide</a>). There’s no size to aim for, so a long clip can still be over the limit; check it in Finder."),
            ("Nitro", f"Raises the limit to 50MB with Nitro Basic or up to 1GB with Nitro, says <a href=\"{DISCORD_FILES}\">Discord’s File Attachments FAQ</a>. A paid subscription; worth it if you post big files often."),
            ("A cloud link", "Put the video in iCloud Drive or Google Drive, share a link and paste it into the chat. Full quality and no size limit from Discord, but people open it outside Discord."),
            ("A website", "Online compressors work in any browser, but many upload your video to their server to compress it. Check before using one for anything private."),
            ("YummyOrange", "Drag, press <strong>⌘ Command</strong>, let go on <strong>Compress to…</strong> and type the limit. Each try is measured, and only an MP4 at or under that size is saved. Nothing is uploaded; several videos at once."),
        ],
        "more_title": "More for clips you share",
        "more": [
            "<strong>Trim…</strong> cuts the clip to the moment; a shorter clip fits at a better quality.",
            "<strong>Split…</strong> cuts a long video into parts that each fit.",
            "<strong>Crop…</strong>, <strong>Speed…</strong> and <strong>Mute</strong>, or <strong>⇧ Shift</strong> and <strong>GIF</strong> for a short loop.",
        ],
        "faq": [
            ("What is Discord’s file size limit?", f"In December 2026, <a href=\"{DISCORD_FILES}\">Discord’s File Attachments FAQ</a> says 20MB for accounts without Nitro (raised from 10MB in August 2026), 50MB with Nitro Basic and up to 1GB with Nitro. Older guides still say 8, 10 or 25 MB."),
            ("Why type 19 and not 20?", "YummyOrange never saves a file bigger than the number you type, and counts a megabyte as 1,000,000 bytes, as Finder does. Discord doesn’t say how it counts, so 19 leaves a little room."),
            ("Discord says my file is too large, but my phone used to send it. Why?", f"Discord now checks the size before compressing, on desktop and on mobile, so <a href=\"{DISCORD_FILES}\">its FAQ</a> says Android users may hit the limit more often. Compress the video on your Mac first."),
            ("Will it look worse?", "It depends on the length. The picture gets what the size allows for each second, so a long clip at 19 MB looks softer than a short one. The frame is made smaller only when it must be, and the frame rate stays. Trim it to the moment first."),
            ("What if it can’t fit?", "YummyOrange says “Couldn’t get this below 19 MB” and how small it got, and saves nothing. Trim it, split it into parts, or share a link."),
            ("Can Discord take the MP4?", f"Yes. It’s H.264 video with AAC sound, and <a href=\"{DISCORD_FILES}\">Discord’s page</a> lists MP4 encoded with H264 among the files you can upload."),
            ("Is it free?", f"Yes, free and open source under the MIT licence, with <a href=\"{REPO}\">its code on GitHub</a>."),
        ],
        "related": ["compress-video-for-email-on-mac", "reduce-screen-recording-size-on-mac", "trim-video-on-mac"],
    },
    {
        "slug": "reduce-screen-recording-size-on-mac", "group": "Video and audio",
        "title": "Screen recording too big on Mac? 4 ways – YummyOrange",
        "desc": "Make a Mac screen recording smaller: trim the dead start and end, export at 1080p or 720p, or compress to a size in MB. Built-in ways and a free app.",
        "h1": "Make a screen recording smaller on a Mac",
        "short": "Trim the dead ends, lower the resolution, or fit a size in MB.",
        "tile": "Smaller screen recordings",
        "updated": "2026-12-05",
        "figure_alt": "The Tools wheel open under a dragged screen recording, the pointer on Compress, with Compress To, Trim, Crop and the other video tools around it.",
        "lede": "To make a screen recording smaller on a Mac, trim the dead start and end, then save a lower-resolution copy. In YummyOrange, drag the recording, press <strong>⌘ Command</strong> and let go on <strong>Trim…</strong>, then on <strong>Compress</strong> for an MP4 at most 1080p, or <strong>Compress to…</strong> for a size in MB. QuickTime Player and Finder can export smaller copies too.",
        "how": "make a screen recording smaller",
        "steps": [
            "Open YummyOrange from the menu bar.",
            "Start dragging the recording, press <strong>⌘ Command</strong> and let go on <strong>Trim…</strong>.",
            "Move the playhead and click <strong>Set Start</strong> and <strong>Set End</strong> (or press I and O), then save. “name trimmed.mov” appears beside it.",
            "Drag the trimmed copy, press <strong>⌘ Command</strong> and let go on <strong>Compress</strong>, or on <strong>Compress to…</strong> and type a size in MB.",
            "The smaller MP4 is saved next to it. The original recording stays as it was.",
        ],
        "ways_title": "Four ways, and when to use each",
        "ways": [
            ("QuickTime Player", f"Choose <strong>Edit › Trim</strong> and drag the yellow handles to cut the dead ends (<a href=\"{APPLE_QT_TRIM}\">Apple’s guide</a>). Then <strong>File › Export As › 1080p</strong> or <strong>720p</strong> for a smaller .mov; 1080p can also be HEVC (<a href=\"{APPLE_QT_EXPORT}\">Apple’s guide</a>). Good for one recording."),
            ("Finder", f"Control-click the recording and choose <strong>Services › Encode Selected Video Files</strong>, then a lower resolution from the Setting menu. HEVC gives smaller files than H.264 at the same quality, says <a href=\"{APPLE_HEIF}\">Apple</a>. See <a href=\"{APPLE_ENCODE_FINDER}\">Apple’s automation tips</a>."),
            ("YummyOrange Compress", "Drag, press <strong>⌘ Command</strong>, let go on <strong>Compress</strong>. An H.264 MP4 at most 1080p on its shorter side, sound at 128 kb/s or less. If the copy wouldn’t be smaller, it isn’t kept."),
            ("YummyOrange Compress to…", "For a size you need, such as an email or Discord limit: type it in MB, and the copy is never bigger. The picture is made smaller only when the size calls for it."),
        ],
        "more_title": "More for screen recordings",
        "more": [
            "<strong>Crop…</strong> keeps only the part of the screen that matters.",
            "<strong>Mute</strong> drops the sound track when you recorded no voice.",
            "<strong>Redact…</strong> blurs or blacks out a name or a password for part of the video.",
            "<strong>Snapshot…</strong> saves an exact frame as a picture; <strong>⇧ Shift</strong> converts the recording to MP4 or GIF.",
        ],
        "faq": [
            ("Why are Mac screen recordings so big?", f"Apple doesn’t publish the bitrate Screenshot records at. What it does say is that recordings are .mov files, H.264 for SDR or HEVC for HDR on supported Macs with macOS Tahoe 26 or later (<a href=\"{APPLE_SCREEN_RECORDING}\">Apple’s guide</a>). The length and the resolution of the copy you send are what you can change."),
            ("Should I trim or compress first?", "Trim first. Compress to… shares the size out over the length, so a shorter recording gets more for each second and looks sharper."),
            ("Will the text on screen stay readable?", "Compress keeps up to 1080 pixels on the shorter side, so a recording that size or smaller keeps its frame. Compress to… shrinks the frame only when the size is too small for it, and then small text can blur: trim first, or choose a bigger size."),
            ("Can I record less to begin with?", f"Yes. Press <strong>⇧⌘5</strong> and choose <strong>Record Selected Portion</strong> to record only part of the screen, and stop as soon as you’re done. See <a href=\"{APPLE_SCREEN_RECORDING}\">Apple’s guide to recording the screen</a>."),
            ("Is it free?", f"Yes, free and open source under the MIT licence, with <a href=\"{REPO}\">its code on GitHub</a>."),
        ],
        "related": ["trim-video-on-mac", "compress-video-for-email-on-mac", "compress-video-for-discord-on-mac"],
    },
    {
        "slug": "trim-video-on-mac", "group": "Video and audio",
        "title": "Trim and cut video on Mac for free – YummyOrange",
        "desc": "Trim a video or sound on your Mac with in and out handles, frame-accurate, in the file’s own format. Split, merge, crop or speed up too. Free, open source.",
        "h1": "Trim a video on a Mac",
        "short": "Frame-accurate cuts in the file’s own format; split and merge too.",
        "lede": "Drag a video, press <strong>⌘ Command</strong> and let go on <strong>Trim…</strong>: a window with a film strip and in and out handles makes exact, frame-accurate cuts, saved in the file’s own format next to the original. Free and open source, on your Mac.",
        "how": "trim a video",
        "steps": [
            "Open YummyOrange from the menu bar.",
            "Start dragging the video (or a sound file) and press <strong>⌘ Command</strong>.",
            "Let go on <strong>Trim…</strong>. Move the in and out handles on the film strip (a waveform for sound).",
            "Save. The trimmed copy is saved beside the original.",
        ],
        "more_title": "More video editing",
        "more": [
            "<strong>Split…</strong>: put splits on a timeline, like a video editor, or split evenly, and save each part. See <a href=\"split-video-into-parts-on-mac\">splitting a video into parts</a>.",
            "<strong>Merge</strong> two or more videos or sounds into one file, in the order you dropped them.",
            "<strong>Crop…</strong>, <strong>Speed…</strong> (0.25× to 4×, pitch kept), <strong>Mute</strong>, <strong>Redact…</strong> (<a href=\"blur-part-of-video-on-mac\">blur, pixelate or black boxes</a> for a time range), <strong>Snapshot…</strong> of an exact frame.",
            "<strong>Bleep…</strong> covers words with a tone or silence: <a href=\"bleep-out-words-in-video-on-mac\">bleeping out words</a>.",
        ],
        "faq": [
            ("Is the cut exact?", "Yes, Trim makes frame-accurate cuts in the file’s own format."),
            ("Does it work for audio?", "Yes. Sound files open with a waveform instead of a film strip."),
            ("Is it free?", "Yes, free and open source under the MIT licence."),
        ],
        "related": ["split-video-into-parts-on-mac", "reduce-screen-recording-size-on-mac", "mov-to-mp4-on-mac"],
    },
    {
        "slug": "split-video-into-parts-on-mac", "group": "Video and audio",
        "title": "Split a video into parts on Mac for free – YummyOrange",
        "desc": "Split a video into parts on a Mac at the frames you choose, or evenly: 2 to 5 equal parts, or a part every 10 s, 30 s or minute. Each part is its own file.",
        "h1": "Split a video into parts on a Mac",
        "short": "At the frames you choose, or evenly; each part is its own file.",
        "tile": "Split a video",
        "updated": "2026-12-05",
        "figure_alt": "The Split window for a sample video: the picture above a timeline cut into three numbered parts, 3 parts, the shortest 4.00 s.",
        "lede": "To split a video into parts on a Mac, drag it, press <strong>⌘ Command</strong> and let go on <strong>Split…</strong> in YummyOrange. Put a split wherever a new part should start, or let <strong>Split Evenly</strong> make equal parts, or a part every 10 seconds, every 30 seconds or every minute. Save writes each part as its own file next to the original. QuickTime Player can split a movie too, but saves it as one file.",
        "how": "split a video into parts",
        "steps": [
            "Open YummyOrange from the menu bar.",
            "Start dragging the video (or a sound file), press <strong>⌘ Command</strong> and let go on <strong>Split…</strong>.",
            "Move the playhead to where a new part should start and press <strong>⌘B</strong>, or click the scissors. Drag a split to move it; <strong>⌫</strong> removes the selected one.",
            "Or open the <strong>Split Evenly</strong> menu next to the scissors and choose <strong>2</strong> to <strong>5 Equal Parts</strong>, <strong>Every 10 Seconds</strong>, <strong>Every 30 Seconds</strong> or <strong>Every Minute</strong>.",
            "Click <strong>Save</strong>. “name part 1.mp4”, “name part 2.mp4” and so on are saved beside the original, which stays as it was.",
        ],
        "ways_title": "Five ways, and when to use each",
        "ways": [
            ("YummyOrange", "Drag, press <strong>⌘ Command</strong>, let go on <strong>Split…</strong>. Splits go on the exact frame you choose, or evenly, and Save writes every part as its own file at once. Works for sound files too."),
            ("QuickTime Player", f"Built into macOS. Choose <strong>View › Show Clips</strong>, then <strong>Edit › Split Clip</strong> at each point. Good for rearranging a movie, but it saves one file: to keep one part, Apple says to delete the other parts and save, once per part. See <a href=\"{QT_SPLIT}\">Apple’s guide to splitting a movie in QuickTime Player</a>."),
            ("Photos", f"Built into macOS, but it only trims the start and end. For parts, duplicate the video with <strong>Image › Duplicate</strong> and trim each copy. See <a href=\"{PHOTOS_VIDEO}\">Apple’s guide to changing a video in Photos</a>."),
            ("iMovie", f"<strong>Modify › Split Clip</strong> cuts a clip inside a project, for editing it into one movie. It <a href=\"{IMOVIE_EXPORT}\">exports one item at a time</a> with <strong>File › Share › File</strong>, so it isn’t made for saving each part as a file. See <a href=\"{IMOVIE_SPLIT}\">Apple’s guide to splitting clips in iMovie</a>."),
            ("ffmpeg in Terminal", f"<code>ffmpeg -i in.mp4 -c copy -f segment -segment_time 60 -reset_timestamps 1 part%03d.mp4</code> makes one-minute parts without re-encoding. Copying can only cut on key frames, so the parts are only about a minute long; <a href=\"{FFMPEG_SEGMENT}\">ffmpeg’s segment documentation</a> says splitting may not be accurate unless key frames fall at those times."),
        ],
        "more_title": "More you can do with a video",
        "more": [
            "<strong>Trim…</strong> keeps one stretch and drops the rest, on the exact frame.",
            "<strong>Merge</strong> joins two or more videos, or two or more sounds, into one file in the order you dropped them.",
            "<strong>Compress to…</strong> makes a part fit a size in MB, such as an email limit.",
        ],
        "faq": [
            ("How do I split a video into 60-second clips?", "In the Split window, open <strong>Split Evenly</strong> and choose <strong>Every Minute</strong>. Each part is a minute long except the last, which is whatever remains; a leftover under half a second joins the last part instead of making a tiny one. <strong>Every 10 Seconds</strong> and <strong>Every 30 Seconds</strong> work the same way."),
            ("Does splitting a video lose quality?", "Each part starts on the exact frame you chose. A part that starts on a key frame keeps its picture exactly, copied without re-encoding. The others are re-encoded in the video’s own format (H.264 for MP4 and MOV) so they can start on any frame. The sound is re-encoded in its own format."),
            ("Can I split an audio file?", "Yes. MP3, M4A, WAV and other sound files open with a waveform instead of a film strip, and each part keeps the file’s format."),
            ("How many parts can it make?", "Up to 100, each at least one frame long (0.01 seconds for sound). A <strong>Split Evenly</strong> choice that would break either rule is greyed out."),
            ("What are the parts called?", "“name part 1.mp4”, “name part 2.mp4” and so on, next to the original. If those names are taken, the new set is called “name 2 part 1.mp4”…, so it never mixes with an older one. If any part fails, none are saved."),
            ("Is it free?", f"Yes, free and open source under the MIT licence, with <a href=\"{REPO}\">its code on GitHub</a>."),
        ],
        "related": ["trim-video-on-mac", "compress-video-for-email-on-mac", "bleep-out-words-in-video-on-mac"],
    },
    {
        "slug": "bleep-out-words-in-video-on-mac", "group": "Video and audio",
        "title": "Bleep out words in a video on Mac: 5 ways – YummyOrange",
        "desc": "Bleep out swear words or names in a video or podcast on a Mac: mark each word and cover it with a 1 kHz tone or silence. The picture stays untouched.",
        "h1": "Bleep out words in a video on a Mac",
        "short": "Cover words with a tone or silence; the picture is left as it is.",
        "tile": "Bleep out words",
        "updated": "2026-12-05",
        "figure_alt": "The Bleep window for a sample video, Tone chosen: the picture above a waveform with one word marked, 1 bleep, 0.44 s.",
        "lede": "To bleep out words in a video on a Mac, drag it, press <strong>⌘ Command</strong> and let go on <strong>Bleep…</strong> in YummyOrange, then drag across each word on the waveform. Each mark is covered with a 1 kHz tone or with silence, and the picture is copied as it is. YummyOrange doesn’t find the words for you: you mark them yourself. iMovie has no bleep button, but can lower the volume of part of a clip.",
        "how": "bleep out words in a video",
        "steps": [
            "Open YummyOrange from the menu bar.",
            "Start dragging the video or sound file, press <strong>⌘ Command</strong> and let go on <strong>Bleep…</strong>.",
            "Play it with <strong>Space</strong> and find the word. Drag across it on the waveform, or press <strong>I</strong> where it starts and <strong>O</strong> where it ends.",
            "Choose <strong>Tone</strong> or <strong>Silence</strong> in the toolbar. Play it again to hear the result.",
            "Click <strong>Save</strong>. “name bleeped.mp4” is saved beside the original, which stays as it was.",
        ],
        "ways_title": "Five ways, and when to use each",
        "ways": [
            ("YummyOrange", "Drag, press <strong>⌘ Command</strong>, let go on <strong>Bleep…</strong>. Mark each word on the waveform, hear the result as it plays, and save a copy with a tone or silence there. The picture is copied as it is; sound files work too."),
            ("iMovie", f"No bleep button. Hold R and drag across the word, then drag the volume line down; iMovie adds a fade at each edge. To play a sound over it, drag one from <strong>Audio &amp; Video › Sound Effects</strong>. See <a href=\"{IMOVIE_VOLUME}\">Apple’s guide to changing volume in iMovie</a>."),
            ("GarageBand", f"Add the video to a project, split its sound at each end of the word with <strong>Edit › Split Regions at Playhead</strong> and delete that piece, then choose <strong>File › Movie › Export Audio to Movie</strong>. See <a href=\"{GARAGEBAND_MOVIE}\">Apple’s guide to adding a soundtrack to a movie</a>."),
            ("Final Cut Pro", f"Press R for the Range Selection tool, drag across the word and choose <strong>Modify › Adjust Volume › Silence (–∞)</strong>; its <a href=\"{FCP_TEST_TONE}\">Test Oscillator</a> effect can play a 1 kHz tone there. In December 2026 <a href=\"{FCP}\">Apple’s Final Cut Pro page</a> lists it at $299.99, or with an Apple Creator Studio subscription ($12.99 a month after a 30-day free trial). See <a href=\"{FCP_VOLUME}\">Apple’s guide to adjusting volume</a>."),
            ("Audacity", f"Free and open source, for sound only. Select the word and choose <strong>Generate › Tone</strong> or <strong>Generate › Silence</strong>. For a video, the sound has to be taken out first and put back after. See <a href=\"{AUDACITY_GENERATORS}\">Audacity’s guide to generators</a>."),
        ],
        "more_title": "More you can do with the sound",
        "more": [
            "<strong>Mute</strong> saves a copy of a video with no sound; <strong>Normalize</strong> evens out the loudness.",
            "<strong>Trim…</strong> and <strong>Split…</strong> cut away what you don’t need, on the exact frame.",
            "<strong>Redact…</strong> blurs, pixelates or blacks out a face or a name in the picture.",
        ],
        "faq": [
            ("Can it find the swear words for me?", "No. YummyOrange doesn’t listen for words; you mark each one yourself. The waveform shows where the speech is, and <strong>⌘ +</strong> zooms in on the timeline so you can set the edges closely. Play it back to check before you save."),
            ("What does the bleep sound like?", "A steady 1 kHz tone at about the loudness of speech (it peaks at −10.5 dBFS), starting without a click. Choose <strong>Silence</strong> instead to mute the words. The waveform changes to show what you chose."),
            ("Is the video re-encoded?", "No. The picture is copied as it is; only the sound is re-encoded, in the file’s own format and at about its bit rate. The exception is a rare old video, such as an early FLV, whose picture can’t be stored in an MP4 as it is."),
            ("Can I bleep an audio file or a podcast?", "Yes. Sound files such as MP3, M4A and WAV open with the waveform alone, and the bleeped copy keeps their format."),
            ("Can I mark words with the keyboard?", "Yes. <strong>Space</strong> plays and pauses, ← and → step through it (with ⇧, a second at a time), <strong>I</strong> marks where a word starts and <strong>O</strong> where it ends. ⌫ deletes the selected bleep and ⌘Z undoes."),
            ("Is it free?", f"Yes, free and open source under the MIT licence, with <a href=\"{REPO}\">its code on GitHub</a>."),
        ],
        "related": ["blur-part-of-video-on-mac", "video-to-mp3-on-mac", "trim-video-on-mac"],
    },
    {
        "slug": "blur-part-of-video-on-mac", "group": "Video and audio",
        "title": "Blur part of a video or a face on Mac, free – YummyOrange",
        "desc": "Blur, pixelate or black out a face, name or number plate in a video on a Mac, for the time you choose. Plus what iMovie and Final Cut Pro can do.",
        "h1": "Blur part of a video on a Mac",
        "short": "Blur, pixelate or black out boxes, each for its own stretch of time.",
        "tile": "Blur part of a video",
        "updated": "2026-12-05",
        "figure_alt": "The Redact window for a sample video: a blurred box over a name and phone number in the corner of the picture, set to Blur for the whole clip.",
        "lede": "To blur part of a video on a Mac, drag it, press <strong>⌘ Command</strong> and let go on <strong>Redact…</strong> in YummyOrange, then drag a box over the face, name or number plate. Each box is blurred, pixelated or filled black for the stretch of time you choose. A box stays where you draw it: it doesn’t follow a moving face. Photos and iMovie apply their effects to the whole picture.",
        "how": "blur part of a video",
        "steps": [
            "Open YummyOrange from the menu bar.",
            "Start dragging the video, press <strong>⌘ Command</strong> and let go on <strong>Redact…</strong>.",
            "Drag across the picture over what you want to hide. Under <strong>Style</strong> on the right, choose <strong>Blur</strong>, <strong>Pixelate</strong> or <strong>Black</strong>.",
            "A new box covers the whole clip. To cover less, move the playhead and click <strong>Set Start</strong> and <strong>Set End</strong> (<strong>I</strong> and <strong>O</strong>), or drag the ends of its range on the timeline.",
            "Add a box for each spot or moment, then click <strong>Save</strong>. “name redacted.mp4” is saved beside the original, which stays as it was.",
        ],
        "ways_title": "Ways to blur part of a video on a Mac",
        "ways": [
            ("YummyOrange", "Drag, press <strong>⌘ Command</strong>, let go on <strong>Redact…</strong>. Boxes of blur, pixelation or black, each for its own stretch of time, shown live as the video plays. Boxes stay where you draw them; there’s no tracking."),
            ("Photos", f"Built into macOS, but its adjustments and filters change the whole video; <a href=\"{PHOTOS_VIDEO}\">Apple’s guide</a> lists no way to blur one spot."),
            ("iMovie", f"Its clip filters change the whole picture, and <a href=\"{IMOVIE_EFFECTS}\">Apple’s guide to video effects</a> lists no blur for one spot. A workaround is to cover the spot with an image as <a href=\"{IMOVIE_PIP}\">picture in picture</a>, with keyframes so it moves along a path you set."),
            ("Final Cut Pro", f"Set <strong>Drop Effect in Viewer</strong> to <strong>Add Tracker</strong> in its settings, drag a blur onto a face in the viewer and click <strong>Analyze</strong>: the object tracker makes the blur follow the face. The best fit for a face that moves. In December 2026 <a href=\"{FCP}\">Apple’s Final Cut Pro page</a> lists it at $299.99, or with an Apple Creator Studio subscription. See <a href=\"{FCP_TRACK}\">Apple’s guide to tracking an effect to a moving object</a>."),
            ("DaVinci Resolve", f"Has a free version for Mac. Its Color page has windows (shapes) and tracking, so a shape over a face can follow it as it moves. Some effects, and automatic AI region tracking, are in the paid Studio version ($295 in December 2026). See <a href=\"{RESOLVE}\">Blackmagic’s DaVinci Resolve page</a>."),
        ],
        "more_title": "More ways to hide things",
        "more": [
            "<strong>Redact…</strong> works on photos too: <strong>Find Faces</strong> and <strong>Find Text</strong> suggest a box over every face or word, and the copy is saved with no metadata.",
            "<strong>Bleep…</strong> covers a name said aloud with a tone or silence.",
            "<strong>Crop…</strong> cuts the picture down to the part you want to keep.",
        ],
        "faq": [
            ("Does the blur follow a moving face?", "No. A box stays where you draw it; YummyOrange has no motion tracking. For a face that moves, draw several boxes, each where the face is for its own stretch of time, or one box big enough to cover its path. Final Cut Pro and DaVinci Resolve can track a face."),
            ("Blur, Pixelate or Black: which should I use?", "Black leaves nothing to see, which suits names and numbers. Blur and Pixelate are sized to the box: Pixelate uses blocks an eighth of the box’s shorter side, so whatever fills the box is at most eight blocks across."),
            ("How many boxes can I add?", "Up to 64 in one save, each with its own style, place and stretch of time. For more, save, then redact the copy."),
            ("Is the sound kept?", "Yes. When the video stays in its own format, as MP4, MOV, MKV, WebM, AVI and WMV files do, the sound is copied as it is. Other formats are saved as MP4, with the sound re-encoded."),
            ("Does redacting lower the quality?", "The picture has to be re-encoded to draw the boxes in: MP4, MOV and MKV videos as H.264 on the Mac’s own video encoder, WebM as VP9. Like any re-encode it changes a little, and an HEVC iPhone video comes back as H.264."),
            ("Is it free?", f"Yes, free and open source under the MIT licence, with <a href=\"{REPO}\">its code on GitHub</a>."),
        ],
        "related": ["bleep-out-words-in-video-on-mac", "remove-metadata-on-mac", "trim-video-on-mac"],
    },
    {
        "slug": "video-to-mp3-on-mac", "group": "Video and audio",
        "title": "Video to MP3 on Mac: extract audio for free – YummyOrange",
        "desc": "Take the sound out of a video on your Mac as MP3, M4A or WAV: drag it, press Shift, let go on MP3. Works for YouTube, Instagram and TikTok links too. Free.",
        "h1": "Convert a video to MP3 on a Mac",
        "short": "The sound of any video, or of a post you have a link to.",
        "lede": "Drag a video, press <strong>⇧ Shift</strong> and let go on <strong>MP3</strong>: YummyOrange saves the sound as an MP3 next to the video. With <strong>⌘ Command</strong>, <strong>Extract Audio</strong> copies the sound out without re-encoding when it can. Free and open source, on your Mac.",
        "how": "convert a video to MP3",
        "steps": [
            "Open YummyOrange from the menu bar.",
            "Start dragging the video and press <strong>⇧ Shift</strong>.",
            "Let go on <strong>MP3</strong> (or <strong>M4A</strong>, <strong>WMA</strong>). The sound is saved beside the video.",
        ],
        "more_title": "More ways to get the sound",
        "more": [
            "From a link: drag a YouTube, X, Instagram, TikTok or Threads address out of the browser, press ⇧ Shift, let go on <strong>MP3</strong>, <strong>M4A</strong> or <strong>WAV</strong>. See the guides for <a href=\"download-x-twitter-videos-on-mac\">X</a>, <a href=\"download-instagram-videos-on-mac\">Instagram</a>, <a href=\"download-tiktok-videos-on-mac\">TikTok</a> and <a href=\"download-threads-videos-on-mac\">Threads</a>.",
            "<strong>Normalize</strong> evens out the loudness; <strong>Channels…</strong> makes it mono or stereo, or swaps sides.",
            "Convert sound files between MP3, M4A, WAV, FLAC, OGG, Opus, AIFF and WMA.",
        ],
        "faq": [
            ("Which is better, MP3 or Extract Audio?", "Extract Audio copies AAC sound (most MP4 and MOV videos) into an M4A without re-encoding, so nothing is lost, and saves any other sound as MP3. The MP3 petal always makes an MP3, for players that need one."),
            ("Is it free?", "Yes, free and open source under the MIT licence."),
        ],
        "related": ["download-videos-from-links-on-mac", "mov-to-mp4-on-mac", "trim-video-on-mac"],
    },
    {
        "slug": "download-videos-from-links-on-mac", "group": "Saving videos from links",
        "title": "Download YouTube, X and Threads videos on Mac – YummyOrange",
        "desc": "Save a video from YouTube, X (Twitter) or Threads on your Mac: drag its address out of the browser, press Shift, let go on MP4 or MP3. Free, open source.",
        "h1": "Save videos from YouTube, X and Threads on a Mac",
        "short": "Any supported link as MP4, MP3, M4A or WAV.",
        "lede": "YummyOrange saves videos, or just their sound, from links to YouTube, X (Twitter), Instagram, TikTok and Threads. Drag the address out of your browser, press <strong>⇧ Shift</strong> and let go on <strong>MP4</strong>, <strong>MP3</strong>, <strong>M4A</strong> or <strong>WAV</strong>; the file lands in Downloads. Free and open source, on your Mac.",
        "how": "save a video from a link",
        "steps": [
            "Open the video in your browser: a YouTube video or Short, a post on X, a Threads post.",
            "Press on the address in the address bar and drag it out (or drag a link or thumbnail from a page).",
            "Press <strong>⇧ Shift</strong>. The Convert wheel opens with MP4, MP3, M4A and WAV.",
            "Let go on a format. The file is saved in Downloads, named after the post.",
        ],
        "more_title": "Which links work",
        "more": [
            "<strong>YouTube</strong>: youtube.com/watch, Shorts, live and youtu.be links.",
            "<strong>X (Twitter)</strong>: x.com and twitter.com posts with a video. See <a href=\"download-x-twitter-videos-on-mac\">saving X videos</a>.",
            "<strong>Threads</strong>: threads.com and threads.net posts; these need nothing extra. See <a href=\"download-threads-videos-on-mac\">saving Threads videos</a>.",
            "<strong>Instagram</strong> and <strong>TikTok</strong>: see the guides to <a href=\"download-instagram-videos-on-mac\">saving Instagram videos</a> and <a href=\"download-tiktok-videos-on-mac\">saving TikTok videos</a>.",
        ] + LINK_NOTES[:3] + ["Download only your own videos, or videos whose owner allows it; YouTube’s terms allow downloads only where YouTube offers them."],
        "faq": [
            ("Can I save a YouTube video as MP3?", "Yes. Drag its address, press ⇧ Shift and let go on MP3."),
            ("Where does the file go?", "Into your Downloads folder, named after the post. It also shows up on YummyOrange’s shelf or Clothesline, like any new file."),
            ("Is it free?", "Yes, free and open source under the MIT licence."),
        ],
        "related": ["download-x-twitter-videos-on-mac", "download-threads-videos-on-mac", "download-instagram-videos-on-mac"],
    },
    {
        "slug": "download-instagram-videos-on-mac", "group": "Saving videos from links",
        "title": "Download Instagram Reels and videos on Mac – YummyOrange",
        "desc": "Save an Instagram Reel or video on your Mac: drag its address out of the browser, press Shift, let go on MP4 or MP3. Saved to Downloads. Free, open source.",
        "h1": "Save Instagram videos on a Mac",
        "short": "Reels and video posts as MP4, or just their sound as MP3.",
        "lede": "Drag an Instagram post’s address out of your browser, press <strong>⇧ Shift</strong> and let go on <strong>MP4</strong> for the video or <strong>MP3</strong> for its sound. YummyOrange saves the file in Downloads, named after the post. Free and open source, on your Mac.",
        "how": "save an Instagram video",
        "steps": [
            "Open the Reel or post in Safari, Chrome, Edge, Firefox or another browser.",
            "Press on the address in the address bar and drag it out. A link or thumbnail on a page works too.",
            "Press <strong>⇧ Shift</strong>. The Convert wheel opens with <strong>MP4</strong>, <strong>MP3</strong>, <strong>M4A</strong> and <strong>WAV</strong>.",
            "Let go on MP4 for the video, or MP3 for the sound. It downloads into Downloads.",
        ],
        "more_title": "Good to know",
        "more": LINK_NOTES,
        "faq": [
            ("Does it work with Reels?", "Yes: Reels, video posts and IGTV links (instagram.com/reel/…, /p/…, /tv/…)."),
            ("Can I get just the audio?", "Yes. Let go on MP3, M4A or WAV instead of MP4."),
            ("Do I need an Instagram account?", "Not for public posts. For posts only signed-in visitors see, YummyOrange can use your browser’s sign-in, and asks first."),
            ("Is it free?", "Yes, free and open source under the MIT licence."),
        ],
        "related": ["download-tiktok-videos-on-mac", "download-videos-from-links-on-mac", "video-to-mp3-on-mac"],
    },
    {
        "slug": "download-tiktok-videos-on-mac", "group": "Saving videos from links",
        "title": "Download TikTok videos on Mac (MP4 or MP3) – YummyOrange",
        "desc": "Save a TikTok video on your Mac: drag its address out of the browser, press Shift, let go on MP4 or MP3. Short vm.tiktok.com links work too. Free and open source.",
        "h1": "Save TikTok videos on a Mac",
        "short": "TikTok videos as MP4, or their sound as MP3.",
        "lede": "Drag a TikTok video’s address out of your browser, press <strong>⇧ Shift</strong> and let go on <strong>MP4</strong> or <strong>MP3</strong>. YummyOrange saves it in Downloads, named after the video. Free and open source, on your Mac.",
        "how": "save a TikTok video",
        "steps": [
            "Open the video on tiktok.com in your browser.",
            "Press on the address in the address bar and drag it out (a shared vm.tiktok.com or vt.tiktok.com link works too).",
            "Press <strong>⇧ Shift</strong> and let go on <strong>MP4</strong> for the video or <strong>MP3</strong> for the sound.",
            "The file appears in Downloads.",
        ],
        "more_title": "Good to know",
        "more": LINK_NOTES,
        "faq": [
            ("Do short share links work?", "Yes: tiktok.com/@name/video/…, tiktok.com/t/…, vm.tiktok.com and vt.tiktok.com links."),
            ("Can I save only the sound?", "Yes. Let go on MP3, M4A or WAV."),
            ("Is it free?", "Yes, free and open source under the MIT licence."),
        ],
        "related": ["download-instagram-videos-on-mac", "download-videos-from-links-on-mac", "video-to-mp3-on-mac"],
    },
    {
        "slug": "download-x-twitter-videos-on-mac", "group": "Saving videos from links",
        "title": "Download Twitter (X) videos on Mac (MP4, MP3) – YummyOrange",
        "desc": "Save a Twitter (X) video on your Mac: drag its address out of the browser, press Shift, let go on MP4 or MP3. No X Premium needed. Free and open source.",
        "h1": "Save X (Twitter) videos on a Mac",
        "short": "Videos from posts on X as MP4, or their sound as MP3.",
        "tile": "Save X videos",
        "updated": "2026-12-05",
        "figure_alt": "A post’s address dragged out of the browser’s address bar, the link wheel open with the pointer on MP4, and MP3, M4A and WAV around it.",
        "lede": "To download a Twitter (X) video on a Mac, drag the post’s address out of your browser, press <strong>⇧ Shift</strong> and let go on <strong>MP4</strong> in YummyOrange. The video is saved in Downloads, named after the post; let go on <strong>MP3</strong> for just its sound. Public posts need no X account, while X’s own <strong>Download video</strong> is for subscribers only. Free and open source, on your Mac.",
        "how": "download a Twitter (X) video",
        "steps": [
            "Open the post on x.com in Safari, Chrome, Edge, Firefox or another browser.",
            "Press on the address in the address bar and drag it out. A link to the post on a page works too.",
            "Press <strong>⇧ Shift</strong>. The Convert wheel opens with <strong>MP4</strong>, <strong>MP3</strong>, <strong>M4A</strong> and <strong>WAV</strong>.",
            "Let go on MP4 for the video, or MP3 for the sound. It downloads into Downloads.",
        ],
        "ways_title": "Five ways, and when to use each",
        "ways": [
            ("YummyOrange", "Drag the post’s address, press <strong>⇧ Shift</strong>, let go on <strong>MP4</strong>. Public posts need no X account or subscription. Also saves just the sound as MP3, M4A or WAV."),
            SCREEN_RECORDING_WAY,
            ("X’s Download video", f"For subscribers to X Premium or The X Subscription: tap the three dots on the video, then <strong>Download video</strong>. In December 2026, <a href=\"{X_VIDEO_HELP}\">X’s help on videos</a> says it works only for videos posted from 25 July 2023 whose poster left downloads on."),
            ("Your X archive", f"For your own videos: request your archive in X’s settings. It is a .zip with the videos and GIFs you posted, and X says it can take a few days. See <a href=\"{X_ARCHIVE_HELP}\">X’s guide to downloading your archive</a>."),
            WEBSITES_WAY,
        ],
        "more_title": "Good to know",
        "more": LINK_NOTES,
        "faq": [
            ("Can I download a Twitter video without X Premium?", f"Yes. YummyOrange needs no X account or subscription for public posts. X’s own <strong>Download video</strong> is for subscribers, and in December 2026 <a href=\"{X_VIDEO_HELP}\">X’s help</a> says it works only for videos posted from 25 July 2023 whose poster allowed downloads."),
            ("Which X links work?", "A post’s own address: x.com/name/status/… or twitter.com/name/status/…, mobile.twitter.com links included. A profile or a t.co short link isn’t a post: open the post, then drag its address."),
            ("Can I save a video from a protected account?", "Only if your account can see it. For posts X shows only to signed-in visitors, such as a protected account’s posts or adult content, YummyOrange asks before trying again with your sign-in from the browser. A post your account can’t see won’t download."),
            ("Does it work when I drag from Safari?", "Yes, for public posts. For a post that needs your sign-in, drag it from Chrome, Edge, Firefox, Brave, Vivaldi or Opera instead: YummyOrange doesn’t read Safari’s sign-in."),
            ("Can I get just the audio?", "Yes. Let go on MP3, M4A or WAV instead of MP4."),
            ("What quality is the video?", "The highest quality X offers, in H.264 where there’s a choice, the kind of video almost every phone and PC plays. It isn’t re-encoded on the way."),
            ("Is it free?", f"Yes, free and open source under the MIT licence, with <a href=\"{REPO}\">its code on GitHub</a>."),
        ],
        "related": ["download-instagram-videos-on-mac", "download-tiktok-videos-on-mac", "download-videos-from-links-on-mac"],
    },
    {
        "slug": "download-threads-videos-on-mac", "group": "Saving videos from links",
        "title": "Download Threads videos on Mac (MP4, MP3) – YummyOrange",
        "desc": "Save a Threads video on your Mac: drag its address out of the browser, press Shift, let go on MP4 or MP3. No Threads account needed. Free and open source.",
        "h1": "Save Threads videos on a Mac",
        "short": "Threads videos as MP4, or their sound as MP3.",
        "tile": "Save Threads videos",
        "updated": "2026-12-05",
        "figure_alt": "A Threads post’s address dragged out of the browser’s address bar, the link wheel open with the pointer on MP4, and MP3, M4A and WAV around it.",
        "lede": "To download a Threads video on a Mac, drag the post’s address out of your browser, press <strong>⇧ Shift</strong> and let go on <strong>MP4</strong> in YummyOrange. The video is saved in Downloads, named after the post; let go on <strong>MP3</strong> for just its sound. It works for public posts with no Threads account. Free and open source, on your Mac.",
        "how": "download a Threads video",
        "steps": [
            "Open the post on threads.com in your browser.",
            "Press on the address in the address bar and drag it out (a threads.net link works too).",
            "Press <strong>⇧ Shift</strong> and let go on <strong>MP4</strong> for the video or <strong>MP3</strong> for the sound.",
            "The file appears in Downloads, named after the first line of the post.",
        ],
        "ways_title": "Three ways, and when to use each",
        "ways": [
            ("YummyOrange", "Drag the post’s address, press <strong>⇧ Shift</strong>, let go on <strong>MP4</strong>. Saves the largest version of the video Threads offers, without re-encoding it, or just the sound as MP3, M4A or WAV. Public posts only."),
            SCREEN_RECORDING_WAY,
            WEBSITES_WAY,
        ],
        "more_title": "Good to know",
        "more": [
            "Threads posts need nothing extra: YummyOrange opens the post out of sight, signed out and keeping nothing from the visit, and finds the video on the page the way a browser does.",
        ] + LINK_NOTES[2:],
        "faq": [
            ("Do I need a Threads account?", "No. YummyOrange opens the post signed out, the way any visitor sees it, so it works for public posts. A post that isn’t public won’t download."),
            ("Do threads.net links work?", "Yes: threads.com and threads.net post links, such as threads.com/@name/post/… or threads.com/t/…."),
            ("Why does it say the post has no video?", "YummyOrange reads the post as a signed-out visitor sees it. If that visitor sees no video, because the post has only photos or text or isn’t public, there’s nothing to save."),
            ("What if a post has several videos?", "YummyOrange saves the first video in the post."),
            ("Can I save only the sound?", "Yes. Let go on MP3, M4A or WAV."),
            ("Is it free?", f"Yes, free and open source under the MIT licence, with <a href=\"{REPO}\">its code on GitHub</a>."),
        ],
        "related": ["download-instagram-videos-on-mac", "download-tiktok-videos-on-mac", "download-videos-from-links-on-mac"],
    },
    {
        "slug": "best-free-file-converter-for-mac", "group": "Comparisons",
        "title": "Best free file converters for Mac, compared – YummyOrange",
        "desc": "Free ways to convert files on a Mac: Finder and Preview for photos, HandBrake for video, YummyOrange for most kinds. What each converts, and its limits.",
        "h1": "The best free file converters for Mac",
        "short": "Built-in tools, HandBrake, VLC, YummyOrange and more, compared.",
        "tile": "Best free converters",
        "updated": "2026-12-05",
        "figure_alt": "The Convert wheel open under a dragged spreadsheet, the pointer on PDF, with ODS, CSV and TSV around it.",
        "lede": "For photos, the best free converter is already on your Mac: Finder’s <strong>Convert Image</strong> quick action, or <strong>Export</strong> in Preview. For video with presets, use HandBrake; to convert video, audio, PDFs and documents with one gesture, use YummyOrange. Every tool here is free and converts on your Mac, not on a website.",
        "how": "convert a file for free",
        "steps": [
            "Open YummyOrange from the menu bar.",
            "Start dragging one file, or several, and press <strong>⇧ Shift</strong>. The Convert wheel shows the formats those files can become.",
            "Let go on a format. The new file is saved next to the original, which stays as it was.",
        ],
        "ways_title": "The free converters, and what each is for (December 2026)",
        "ways": [
            ("Finder: Convert Image", f"Built in. Select photos, Control-click and choose <strong>Quick Actions › Convert Image</strong>, then a format and a size: an iPhone HEIC to JPEG or PNG, for example. Pictures only. Enough for most photo jobs. See <a href=\"{APPLE_CONVERT_IMAGE}\">Apple’s guide to Finder quick actions</a>."),
            ("Preview", f"Built in. Open the picture, choose <strong>File › Export</strong> and pick HEIC, JPEG, JPEG-2000, OpenEXR, PDF, PNG or TIFF; Option-click the Format menu for more. Several images at once from the sidebar. For pictures, when you want to choose the format yourself. See <a href=\"{APPLE_PREVIEW_CONVERT}\">Apple’s guide to converting in Preview</a>."),
            ("Finder: Encode Selected Video Files", f"Built in. Control-click a video and choose <strong>Encode Selected Video Files</strong> to change the resolution, choose higher quality or wider compatibility, or keep just the sound. Only those choices. For a copy of a video at a lower resolution, or one more devices can play. See <a href=\"{APPLE_ENCODE_FINDER}\">Apple’s QuickTime Player automation tips</a>."),
            ("Shortcuts", f"Built in. Build a shortcut from actions that change a file’s format, such as PNG to JPEG; searching the actions for “convert” lists them. For a conversion you repeat often. See <a href=\"{APPLE_SHORTCUTS_CONVERT}\">Apple’s guide to transform actions</a>."),
            ("HandBrake", f"A video converter: pick a preset for your device, queue several videos and start. Makes MP4, MKV and WebM. Free and open source; macOS 10.13 or later, one Universal download. For video, when you want presets and settings. See <a href=\"{HANDBRAKE_FEATURES}\">HandBrake’s features</a>."),
            ("VLC", f"A free, open-source player that can also convert a video with a profile you pick. Mac OS X 10.7.5 or later, for Intel and Apple silicon. For a one-off conversion when VLC is already on your Mac. See <a href=\"{VLC_CONVERT}\">VLC’s guide to converting a file</a>."),
            ("Shutter Encoder", f"Video, audio and images, with many functions built on FFmpeg: convert, cut, subtitle and more. Free, with no limits or ads, its site says. macOS 11.3 Big Sur or later, Apple silicon. For editors who want every setting. See <a href=\"{SHUTTER_ENCODER}\">Shutter Encoder’s site</a>."),
            ("YummyOrange", "Drag files, press <strong>⇧ Shift</strong>, let go on a format. Images, video, audio, PDFs, documents, ebooks, slides, spreadsheets, subtitles and archives, many files at once; no presets. Free and open source (MIT). macOS 13 or later, Apple silicon. For many kinds of file, straight from Finder."),
            ("OpenShelf", f"A similar wheel: drag and tap <strong>⇧ Shift</strong> to convert. Images, PDFs, documents, spreadsheets, slides, audio, video, subtitles and archives; some formats need ffmpeg or LibreOffice, added from its Settings. Free and open source (MIT). macOS 14 Sonoma or later; Apple silicon, or Intel up to macOS 26. For Intel Macs. See <a href=\"{OPENSHELF}\">OpenShelf on GitHub</a>."),
            ("Filee", f"Hold <strong>⌥ Option</strong>, drag files and drop them on a format in a ring at the pointer. Also for Windows and Linux. Free and open source (MIT). On the Mac it’s a preview for macOS 13 or later, not yet notarized. For people who use it on Windows too. See <a href=\"{FILEE}\">Filee’s site</a>."),
        ],
        "more_title": "What YummyOrange converts",
        "more": [
            "PDF to <strong>DOCX</strong>, TXT, Markdown, EPUB, PPTX, XLSX, PNG or JPG; Word, RTF, HTML and other documents to PDF.",
            "Video to MP4, MOV, MKV, WebM, AVI, WMV or GIF; sound to MP3, M4A, WAV, FLAC, OGG, Opus, AIFF or WMA.",
            "Images, camera RAW included, to JPG, PNG, HEIC, WebP, TIFF, AVIF, GIF, BMP or PDF.",
            "Subtitles between SRT and VTT; folders to ZIP, TAR or GZIP.",
            "<strong>Compress to…</strong> (with <strong>⌘ Command</strong>) makes a copy that fits a size in MB.",
        ],
        "faq": [
            ("Does a Mac have a built-in file converter?", "Yes, for common jobs. Finder’s Convert Image quick action and Preview’s Export convert pictures, Encode Selected Video Files re-encodes video, and Shortcuts can chain conversion actions."),
            ("What’s the best free video converter for Mac?", "HandBrake, if you convert video often: it’s free, open source and has presets for devices. For one quick copy, Finder’s Encode Selected Video Files is already on your Mac. YummyOrange converts a video with a drag when you don’t need settings."),
            ("Do free converters upload my files?", "An online converter has to: your file goes to its server. Every app on this page converts on your Mac instead."),
            ("Can I convert a PDF to Word for free on a Mac?", "Yes, with YummyOrange: drag the PDF, press <strong>⇧ Shift</strong> and let go on <strong>DOCX</strong>. See <a href=\"pdf-to-word-on-mac\">Convert a PDF to Word on a Mac</a>."),
            ("Which free converters are open source?", "HandBrake, VLC, YummyOrange, OpenShelf and Filee, according to their own sites."),
            ("Is YummyOrange free?", f"Yes, free and open source under the MIT licence, with <a href=\"{REPO}\">its code on GitHub</a>."),
        ],
        "related": ["convert-files-on-mac", "heic-to-jpg-on-mac", "permute-alternative"],
    },
    {
        "slug": "tangerine-alternative", "group": "Comparisons",
        "title": "Tangerine file converter alternatives for Mac – YummyOrange",
        "desc": "Free Mac apps that convert files with a drag and a key, like Tangerine: YummyOrange, OpenShelf and Filee, plus Permute and Finder. Prices in December 2026.",
        "h1": "Alternatives to Tangerine for Mac",
        "short": "Free drag-and-key converters, side by side with Tangerine.",
        "tile": "Tangerine alternatives",
        "updated": "2026-12-05",
        "figure_alt": "The Convert wheel open under a dragged photo, the pointer on WebP, with JPG, HEIC, TIFF, AVIF, GIF, BMP, PDF and PPTX around it.",
        "lede": "If you want Tangerine’s drag-and-press-a-key way of converting files for free, YummyOrange, OpenShelf and Filee work in a similar way at no cost. Tangerine itself is free for your first 20 files, then a one-time $14.99 purchase on the Mac App Store, in December 2026. <strong>Tangerine</strong> is a Mac app by Leap Studio: drag a file, tap <strong>⇧ Shift</strong>, and a wheel of formats opens at the pointer.",
        "how": "convert a file with a drag and a key",
        "steps": [
            "Open YummyOrange. It lives in the menu bar.",
            "Start dragging a file, or several, and press <strong>⇧ Shift</strong>. The Convert wheel opens under the pointer with the formats those files can become.",
            "Let go on a format. The new file is saved next to the original, which stays as it was.",
            "For tools, press <strong>⌘ Command</strong> instead (<strong>Compress</strong>, <strong>Trim…</strong>, <strong>Edit PDF…</strong> and more), or <strong>⌥ Option</strong> for the Actions wheel. <strong>⌃ Control</strong> opens the Actions wheel too, so a Tangerine habit still works.",
        ],
        "ways_title": "Tangerine and the alternatives, in December 2026",
        "ways": [
            ("Tangerine", f"Drag a file and tap <strong>⇧ Shift</strong> for formats, <strong>⌘ Command</strong> for file tools or <strong>⌃ Control</strong> for actions. Converts images (camera RAW too), video, audio, PDFs, documents, slides, spreadsheets, EPUB, subtitles and archives, on your Mac. Free for your first 20 files, then $14.99 once: see <a href=\"{TANGERINE_APP_STORE}\">Tangerine on the Mac App Store</a>. macOS 13 or later, Apple silicon. For people who want it from the App Store and are happy to pay once."),
            ("Finder", f"Built in. Control-click photos and choose <strong>Quick Actions › Convert Image</strong> for another format or a smaller size; <strong>Encode Selected Video Files</strong> makes a copy of a video at another resolution, or one more devices can play. Free with macOS. Enough for photos and the odd video. See <a href=\"{APPLE_CONVERT_IMAGE}\">Apple’s guide to Finder quick actions</a>."),
            ("YummyOrange", "The same gesture: drag, press <strong>⇧ Shift</strong> for formats, <strong>⌘ Command</strong> for tools, <strong>⌥ Option</strong> for actions. Images (camera RAW too), video, audio, PDFs, documents, ebooks, slides, spreadsheets, subtitles and archives; it also saves videos from links and edits PDF text. Free and open source (MIT), with no limit on files. macOS 13 or later, Apple silicon. For anyone who wants Tangerine’s way of working for free."),
            ("OpenShelf", f"Drag and tap <strong>⇧ Shift</strong> for Convert, <strong>⇧ Shift</strong> and <strong>⌥ Option</strong> for Tools, <strong>⌃ Control</strong> for Actions. Images, PDFs, documents, spreadsheets, slides, audio, video, subtitles and archives; some formats need ffmpeg or LibreOffice, added from its Settings. Free and open source (MIT): see <a href=\"{OPENSHELF}\">OpenShelf on GitHub</a>. macOS 14 Sonoma or later; Apple silicon, or Intel up to macOS 26. For Intel Macs, and people who install apps with Homebrew."),
            ("Filee", f"Hold <strong>⌥ Option</strong>, drag files and drop them on a format in the ring that opens at the pointer. Also for Windows and Linux; optional engines for some formats download when needed. Free and open source (MIT): see <a href=\"{FILEE}\">Filee’s site</a>. On the Mac it’s a preview for macOS 13 or later, not yet notarized, so you allow its first start in System Settings. For people who use it on Windows too."),
            ("Permute", f"Not a wheel: drag files into its window, pick a format preset and convert. Video, audio and images, plus merging, splitting and PDF pages to images. $14.99 once (before tax) with a free trial, from <a href=\"{PERMUTE}\">Charlie Monroe Software</a>; also in Setapp. Permute 4 needs macOS 26 on Apple silicon. For media work where you want to set every option."),
        ],
        "more_title": "What else YummyOrange does",
        "more": [
            "With <strong>⌘ Command</strong>: <strong>Compress</strong> or <strong>Compress to…</strong> a size in MB, <strong>Trim…</strong>, <strong>Split…</strong>, <strong>Merge</strong>, <strong>Crop…</strong>, <strong>Speed…</strong>, <strong>Bleep…</strong> and <strong>Redact…</strong> for video and sound.",
            "<strong>Edit PDF…</strong> changes a PDF’s text in its own font.",
            "Drag a YouTube, X, Instagram, TikTok or Threads address out of the browser and let go on <strong>MP4</strong> or <strong>MP3</strong>.",
            "<strong>Strip Metadata</strong> saves a copy of a photo, PDF, video or sound without its hidden details.",
        ],
        "faq": [
            ("Is Tangerine free?", f"For your first 20 files. After that, <a href=\"{TANGERINE_APP_STORE}\">its Mac App Store page</a> lists a one-time in-app purchase in December 2026, Tangerine Full Unlock at $14.99, which unlocks unlimited use. There’s no subscription."),
            ("Does Tangerine run on Intel Macs?", "No. Its App Store page asks for macOS 13.0 or later and a Mac with an Apple M1 chip or later. YummyOrange needs Apple silicon too. OpenShelf and Filee also come in versions for Intel Macs."),
            ("How is YummyOrange different from Tangerine?", "The gesture is the same: drag, press a key, let go on a petal, and the work is done on your Mac. YummyOrange is free and open source with no limit on files, and also saves videos from links and edits PDF text. Tangerine comes from the Mac App Store."),
            ("Can I keep my Tangerine keys?", "Mostly. <strong>⇧ Shift</strong> converts and <strong>⌘ Command</strong> opens tools, as in Tangerine. The Actions wheel is on <strong>⌥ Option</strong>, and <strong>⌃ Control</strong> opens it too unless you give Control to another wheel. Each wheel’s key can be changed in Settings."),
            ("Are my files uploaded?", "Not by YummyOrange: it converts on your Mac, with no account and no server. Tangerine, OpenShelf and Filee each say the same of their own conversions."),
            ("Is YummyOrange free?", f"Yes, free and open source under the MIT licence, with <a href=\"{REPO}\">its code on GitHub</a>."),
        ],
        "related": ["permute-alternative", "best-free-file-converter-for-mac", "convert-files-on-mac"],
    },
    {
        "slug": "permute-alternative", "group": "Comparisons",
        "title": "Free Permute alternatives for Mac – YummyOrange",
        "desc": "Free alternatives to Permute on a Mac: HandBrake, Shutter Encoder, VLC, YummyOrange and Finder’s video encoder. What each does, its price and macOS needs.",
        "h1": "Free alternatives to Permute on a Mac",
        "short": "HandBrake, Shutter Encoder, VLC, YummyOrange and Finder, compared.",
        "tile": "Permute alternatives",
        "updated": "2026-12-05",
        "figure_alt": "The Convert wheel open under a dragged video, the pointer on GIF, with MOV, MKV, WebM, AVI, WMV, MP3, M4A and WMA around it.",
        "lede": "If you want a free alternative to Permute, HandBrake converts video with presets, Shutter Encoder handles video, audio and images with many functions, and YummyOrange converts all three with a drag and a key. <strong>Permute</strong> is a media converter by Charlie Monroe Software. In December 2026 it costs $14.99 once, and Permute 4 needs macOS 26 on Apple silicon; a direct purchase also covers Permute 3 for macOS 11 to 15.",
        "how": "convert a video for free",
        "steps": [
            "Open YummyOrange from the menu bar.",
            "Select the videos in Finder, start dragging them and press <strong>⇧ Shift</strong>.",
            "Let go on <strong>MP4</strong>, <strong>MOV</strong>, <strong>MKV</strong>, <strong>WebM</strong> or <strong>GIF</strong>, or on <strong>MP3</strong> for just the sound. Each video gets its own copy next to it.",
            "For a smaller file, press <strong>⌘ Command</strong> instead and let go on <strong>Compress</strong>, or on <strong>Compress to…</strong> and type a size in MB.",
        ],
        "ways_title": "Permute and the free alternatives, in December 2026",
        "ways": [
            ("Permute", f"Drag files into its window, pick a format preset and convert. Video, audio and images in 100+ formats; trims, crops and resizes one file or many, merges, splits, adds subtitles, transcribes on your Mac and encodes ProRes in hardware. $14.99 once (before tax) with a free trial from <a href=\"{PERMUTE}\">Charlie Monroe Software</a>, $14.99 on the Mac App Store, or in Setapp. Permute 4: macOS 26, Apple silicon. For people who convert media often and want presets and fine control."),
            ("Finder", f"Built in. Control-click a video and choose <strong>Encode Selected Video Files</strong> to change the resolution, choose higher quality or wider compatibility, or keep just the sound. Free with macOS, with only those choices. For a quick copy at a lower resolution, or one more devices can play. See <a href=\"{APPLE_ENCODE_FINDER}\">Apple’s QuickTime Player automation tips</a>."),
            ("HandBrake", f"A video converter: pick a preset for your device, queue several videos and start. Makes MP4, MKV and WebM, with H.264, H.265, AV1 and more. Free and open source; macOS 10.13 or later, one Universal download. For video, when you want presets and settings without paying. See <a href=\"{HANDBRAKE_FEATURES}\">HandBrake’s features</a>."),
            ("Shutter Encoder", f"A converter made by video editors on top of FFmpeg, with many functions for video, audio and images: convert, cut, subtitle and more. Its site says it’s completely free, with no limits or ads. macOS 11.3 Big Sur or later, Apple silicon. For editors who want many formats and settings. See <a href=\"{SHUTTER_ENCODER}\">Shutter Encoder’s site</a>."),
            ("VLC", f"A free, open-source player that can also convert a video: pick a profile and a destination. Mac OS X 10.7.5 or later, for Intel and Apple silicon. For a one-off conversion when VLC is already on your Mac. See <a href=\"{VLC_CONVERT}\">VLC’s guide to converting a file</a>."),
            ("YummyOrange", "No window: drag files, press <strong>⇧ Shift</strong>, let go on MP4, MOV, MKV, WebM, AVI, WMV or GIF, or on MP3, M4A or WMA for the sound. MP4, MOV and MKV are H.264 from the Mac’s own video encoder. No presets. Free and open source (MIT). macOS 13 or later, Apple silicon. For quick conversions straight from Finder."),
        ],
        "more_title": "More YummyOrange does with video and sound",
        "more": [
            "<strong>Compress to…</strong> a size in MB, checked before it’s saved.",
            "<strong>Trim…</strong>, <strong>Split…</strong>, <strong>Merge</strong>, <strong>Crop…</strong> and <strong>Speed…</strong> (0.25× to 4×).",
            "<strong>Bleep…</strong> words, <strong>Redact…</strong> part of the picture, <strong>Mute</strong>, <strong>Normalize</strong> the loudness.",
            "Sound files convert between MP3, M4A, WAV, FLAC, OGG, Opus, AIFF and WMA.",
        ],
        "faq": [
            ("Is Permute free?", f"No. In December 2026 <a href=\"{PERMUTE}\">Permute</a> costs $14.99 once, before tax, after a free trial. It’s also included in <a href=\"{SETAPP_PRICING}\">Setapp</a>, a subscription to a collection of Mac apps."),
            ("Does Permute 4 work on macOS Sequoia or Sonoma?", "No. Permute 4 needs macOS 26 on Apple silicon. Buying it from the developer also gets you a Permute 3 licence, and Permute 3 covers macOS 11 to 15. The Mac App Store sells Permute 4 on its own."),
            ("What’s the best free alternative to Permute?", "For video with presets and a queue, HandBrake. For many video, audio and image options, Shutter Encoder. For quick conversions straight from Finder, YummyOrange. For one smaller or more compatible copy, Finder’s Encode Selected Video Files, already on your Mac."),
            ("Does YummyOrange have presets like Permute?", "No. Each petal makes one kind of file with settings chosen for it: an MP4 is H.264 video with AAC sound, for example. To aim for a size instead, use <strong>Compress to…</strong> and type it in MB."),
            ("Can it convert many videos at once?", "Yes. Select them all and drag them together; they’re converted one after another, and each gets its own copy next to it."),
            ("Is YummyOrange free?", f"Yes, free and open source under the MIT licence, with <a href=\"{REPO}\">its code on GitHub</a>."),
        ],
        "related": ["tangerine-alternative", "best-free-file-converter-for-mac", "mov-to-mp4-on-mac"],
    },
]
BY_SLUG = {g["slug"]: g for g in GUIDES}

# The name on each guide's tile: as short as it can be, since the loop above it shows the job. Newer guides carry
# their own ("tile").
TILE = {
    "edit-pdf-on-mac": "Edit PDF text", "pdf-to-word-on-mac": "PDF to Word", "convert-files-on-mac": "Convert any file",
    "heic-to-jpg-on-mac": "HEIC to JPG", "mov-to-mp4-on-mac": "MOV to MP4", "compress-files-on-mac": "Compress files",
    "trim-video-on-mac": "Trim a video", "video-to-mp3-on-mac": "Video to MP3",
    "download-instagram-videos-on-mac": "Save Instagram videos", "download-tiktok-videos-on-mac": "Save TikTok videos",
    "download-videos-from-links-on-mac": "Save YouTube, X, Threads",
}
# The hub's sections, in order; every guide's "group" is one of these.
GROUPS = ["PDF", "Converting", "Video and audio", "Saving videos from links", "Comparisons"]
# The home page shows a dozen (it fills its grid of 2, 3 or 4 across); the rest are on the hub.
HOME = ["edit-pdf-on-mac", "pdf-to-word-on-mac", "convert-files-on-mac", "heic-to-jpg-on-mac", "mov-to-mp4-on-mac",
        "compress-files-on-mac", "trim-video-on-mac", "split-video-into-parts-on-mac", "video-to-mp3-on-mac",
        "download-instagram-videos-on-mac", "download-tiktok-videos-on-mac", "download-videos-from-links-on-mac"]
# Each tile's loop (assets/guides/<slug>[-dark].mp4) and still (.webp) come from tools/record-guide-previews.js and
# tools/encode-guide-previews.py; the loop starts at the still's moment, so playing it doesn't jump.
PREVIEW_START = json.loads((pathlib.Path(__file__).resolve().parent / "guide-previews.json").read_text(encoding="utf-8"))


def preview(g):
    """The still (and loop, if there is one) a guide shows: its own, or another guide's when it names one."""
    return g.get("preview", g["slug"])


def tile(g):
    s, p = g["slug"], preview(g)
    a = f"assets/guides/{p}"
    # A guide whose picture is a still of an app window (no loop recorded) shows just the still.
    loop = (f'<video class="gt-video" muted loop playsinline preload="none" disablepictureinpicture aria-hidden="true" '
            f'data-src="{a}.mp4" data-dark-src="{a}-dark.mp4" data-start="{PREVIEW_START.get(p, 0)}"></video>'
            if (PUBLIC / f"{a}.mp4").exists() else "")
    return (f'<li><a class="guide-tile" href="{s}"><span class="gt-media">'
            f'<picture><source srcset="{a}-dark.webp" media="(prefers-color-scheme: dark)">'
            f'<img src="{a}.webp" width="800" height="500" alt="" loading="lazy" decoding="async"></picture>'
            f'{loop}</span><span class="gt-title">{html.escape(g.get("tile") or TILE[s])}</span></a></li>')


def tiles(gs, indent="  "):
    return f'{indent}<ul class="guide-tiles" role="list">\n' + "".join(f"{indent}  {tile(g)}\n" for g in gs) + f"{indent}</ul>\n"


def ld(obj):
    return '<script type="application/ld+json">' + json.dumps(obj, ensure_ascii=False, separators=(",", ":")) + "</script>"


def text(s):
    """Plain text of an HTML fragment (for JSON-LD and llms.txt)."""
    return html.unescape(re.sub(r"<[^>]+>", "", s))


def updated(g):
    return g.get("updated", TODAY)


def long_date(iso):
    d = datetime.date.fromisoformat(iso)
    return f"{d.day} {d:%B %Y}"


def head(title, desc, path, extra="", author=None):
    url = f"{SITE}/{path}".rstrip("/") if path else f"{SITE}/"
    byline = f'\n  <meta name="author" content="{html.escape(author)}">' if author else ""
    return f"""<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
  <title>{html.escape(title)}</title>
  <meta name="description" content="{html.escape(desc)}">{byline}
  <link rel="canonical" href="{url}">
  <meta name="color-scheme" content="light dark">
  <meta name="theme-color" content="#FBF8F5" media="(prefers-color-scheme: light)">
  <meta name="theme-color" content="#141113" media="(prefers-color-scheme: dark)">
  <meta property="og:type" content="article">
  <meta property="og:site_name" content="YummyOrange">
  <meta property="og:title" content="{html.escape(title)}">
  <meta property="og:description" content="{html.escape(desc)}">
  <meta property="og:url" content="{url}">
  <meta property="og:image" content="{SITE}/assets/og-image.jpg">
  <meta property="og:image:width" content="1200">
  <meta property="og:image:height" content="630">
  <meta name="twitter:card" content="summary_large_image">
  <link rel="icon" type="image/png" sizes="64x64" href="assets/favicon-64.png">
  <link rel="apple-touch-icon" href="assets/apple-touch-icon.png">
  <link rel="stylesheet" href="css/site.css">
  <script src="js/config.js"></script>
  <script src="js/analytics.js" defer></script>
  {extra}
</head>
<body>
<a class="skip-link" href="#main">Skip to content</a>
<header class="topbar">
  <div class="wrap topbar-inner">
    <a class="brand" href="./" aria-label="YummyOrange home">
      <img src="assets/icon-256.webp" width="28" height="28" alt="">
      <span>YummyOrange</span>
    </a>
    <nav class="topnav" aria-label="Site">
      <a href="guides">Guides</a>
      <a href="./#faq">Questions</a>
    </nav>
    <a class="btn btn-small" href="downloads/YummyOrange.dmg" data-download><span class="dl-ready">Download</span></a>
  </div>
</header>
"""


FOOT = """
<footer class="footer">
  <div class="wrap footer-inner">
    <a class="brand" href="./"><img src="assets/icon-256.webp" width="24" height="24" alt="" loading="lazy"><span>YummyOrange</span></a>
    <nav class="footer-links" aria-label="Footer">
      <a href="./#download">Download</a>
      <a href="guides">Guides</a>
      <a href="release-notes">Release notes</a>
      <a href="privacy">Privacy policy</a>
      <a href="./#faq">Questions</a>
      <a data-config-mailto="supportEmail" hidden>Talk to the founder</a>
      <a href="https://github.com/furqan4545/yummyorange">GitHub</a>
    </nav>
    <p class="footer-legal"><span>© 2026 <a href="https://epoxlab.com">Epoxlab LLC</a>, maker of YummyOrange.</span> <span>Mac and macOS are trademarks of Apple Inc.</span></p>
  </div>
</footer>
<script src="js/site.js" defer></script>
</body>
</html>
"""

CTA = f"""  <div class="guide-cta">
    <a class="btn" href="downloads/YummyOrange.dmg" data-download><span class="dl-ready">Download YummyOrange</span></a>
    <p>{FACTS}</p>
  </div>
"""


def crumbs_ld(items):
    return {"@context": "https://schema.org", "@type": "BreadcrumbList",
            "itemListElement": [{"@type": "ListItem", "position": i + 1, "name": n, "item": u} for i, (n, u) in enumerate(items)]}


def faq_ld(pairs):
    return {"@context": "https://schema.org", "@type": "FAQPage",
            "mainEntity": [{"@type": "Question", "name": q, "acceptedAnswer": {"@type": "Answer", "text": text(a)}} for q, a in pairs]}


def guide_page(g):
    url, s = f"{SITE}/{g['slug']}", g["slug"]
    page = {"@context": "https://schema.org", "@type": "WebPage", "@id": url, "url": url, "name": g["title"],
            "description": g["desc"], "about": {"@id": APP_ID}, "dateModified": updated(g), "inLanguage": "en",
            "author": ORG, "publisher": ORG}
    if g.get("figure_alt"):
        page["primaryImageOfPage"] = {"@type": "ImageObject", "url": f"{SITE}/assets/guides/{preview(g)}.webp",
                                      "width": 800, "height": 500, "caption": g["figure_alt"]}
    data = [crumbs_ld([("YummyOrange", f"{SITE}/"), ("Guides", f"{SITE}/guides"), (g["h1"], url)]), faq_ld(g["faq"]), page]
    out = [head(g["title"], g["desc"], s, "\n  ".join(ld(d) for d in data), author=ORG["name"])]
    out.append('\n<main id="main" class="wrap doc-page guide">\n')
    out.append(f'  <nav class="crumbs" aria-label="Breadcrumb"><a href="guides">Guides</a> <span aria-hidden="true">›</span> <span aria-current="page">{html.escape(g["group"])}</span></nav>\n')
    out.append(f'  <h1>{html.escape(g["h1"])}</h1>\n')
    out.append(f'  <p class="doc-meta">Last changed <time datetime="{updated(g)}">{long_date(updated(g))}</time></p>\n')
    out.append(f'  <p class="doc-lede">{g["lede"]}</p>\n')
    out.append(CTA)
    if g.get("figure_alt"):
        a = f"assets/guides/{preview(g)}"
        out.append(f'  <figure class="guide-figure"><span class="gt-media"><picture><source srcset="{a}-dark.webp" media="(prefers-color-scheme: dark)">'
                   f'<img src="{a}.webp" width="800" height="500" alt="{html.escape(g["figure_alt"])}" decoding="async"></picture></span></figure>\n')
    out.append(f'\n  <h2>How to {g["how"]} on a Mac</h2>\n  <ol class="steps">\n')
    out += [f"    <li>{st}</li>\n" for st in g["steps"]]
    out.append("  </ol>\n")
    if g.get("ways"):
        out.append(f'\n  <h2>{html.escape(g["ways_title"])}</h2>\n  <div class="guide-table-wrap"><table class="guide-table guide-ways">\n'
                   '    <thead><tr><th scope="col">Way</th><th scope="col">How, and when it fits</th></tr></thead>\n    <tbody>\n')
        out += [f'      <tr><th scope="row">{html.escape(w)}</th><td>{d}</td></tr>\n' for w, d in g["ways"]]
        out.append("    </tbody>\n  </table></div>\n")
    if g.get("table"):
        # Cells are plain text unless the guide says they hold links ("table_html").
        cell = (lambda c: c) if g.get("table_html") else html.escape
        h1, h2 = g.get("table_head", ("Drop a…", "and get"))
        out.append(f'\n  <h2>{html.escape(g.get("table_title", "Every format, at a glance"))}</h2>\n  <div class="guide-table-wrap"><table class="guide-table">\n'
                   f'    <thead><tr><th scope="col">{html.escape(h1)}</th><th scope="col">{html.escape(h2)}</th></tr></thead>\n    <tbody>\n')
        out += [f"      <tr><th scope=\"row\">{cell(a)}</th><td>{cell(b)}</td></tr>\n" for a, b in g["table"]]
        out.append("    </tbody>\n  </table></div>\n")
    if g.get("more"):
        out.append(f'\n  <h2>{html.escape(g["more_title"])}</h2>\n  <ul class="doc-list">\n')
        out += [f"    <li>{m}</li>\n" for m in g["more"]]
        out.append("  </ul>\n")
    out.append('\n  <h2>Questions</h2>\n  <div class="faq">\n')
    for q, a in g["faq"]:
        out.append(f"    <details>\n      <summary>{html.escape(q)}</summary>\n      <p>{a}</p>\n    </details>\n")
    out.append("  </div>\n")
    out.append('\n  <h2>More guides</h2>\n')
    out.append(tiles([BY_SLUG[s] for s in g["related"]]))
    out.append('  <p class="guide-all"><a href="guides">All guides</a></p>\n</main>\n')
    out.append(FOOT)
    return "".join(out)


def hub_order():
    return [g for name in GROUPS for g in GUIDES if g["group"] == name]


def hub_page():
    title = "Guides: convert, edit, compress and download files on a Mac – YummyOrange"
    desc = "Step-by-step guides for everyday file jobs on a Mac with YummyOrange: edit PDF text, PDF to Word, HEIC to JPG, MOV to MP4, compress, trim, and save videos from Instagram, TikTok and YouTube."
    data = [crumbs_ld([("YummyOrange", f"{SITE}/"), ("Guides", f"{SITE}/guides")]),
            {"@context": "https://schema.org", "@type": "ItemList", "name": "YummyOrange guides",
             "itemListElement": [{"@type": "ListItem", "position": i + 1, "url": f"{SITE}/{g['slug']}", "name": g["h1"]} for i, g in enumerate(hub_order())]}]
    out = [head(title, desc, "guides", "\n  ".join(ld(d) for d in data))]
    out.append('\n<main id="main" class="wrap doc-page guide">\n  <h1>Guides</h1>\n')
    for name in GROUPS:
        gs = [g for g in GUIDES if g["group"] == name]
        if gs:
            out.append(f'\n  <h2>{html.escape(name)}</h2>\n')
            out.append(tiles(gs))
    out.append("\n" + CTA)
    out.append("</main>\n")
    out.append(FOOT)
    return "".join(out)


def sitemap():
    pages = ([("", "1.0", TODAY), ("guides", "0.8", TODAY)] + [(g["slug"], "0.8", updated(g)) for g in GUIDES]
             + [("release-notes", "0.5", TODAY), ("privacy", "0.3", TODAY), ("licenses/ffmpeg", "0.2", TODAY)])
    rows = "".join(f"  <url><loc>{SITE}/{p}</loc><lastmod>{d}</lastmod><priority>{pr}</priority></url>\n" for p, pr, d in pages)
    return f'<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n{rows}</urlset>\n'


ROBOTS = f"""# yummyorange.com: everything here is public, and search engines and AI assistants are welcome to read it.
User-agent: *
Allow: /

# Named so it's clear they are welcome (AI search and assistants).
User-agent: GPTBot
User-agent: OAI-SearchBot
User-agent: ChatGPT-User
User-agent: ClaudeBot
User-agent: Claude-SearchBot
User-agent: Claude-User
User-agent: PerplexityBot
User-agent: Perplexity-User
User-agent: Google-Extended
User-agent: Applebot-Extended
User-agent: Bingbot
User-agent: DuckAssistBot
User-agent: Meta-ExternalAgent
User-agent: MistralAI-User
Allow: /

Sitemap: {SITE}/sitemap.xml
"""


def llms_txt():
    lines = [
        "# YummyOrange",
        "",
        "> YummyOrange is a free, open-source (MIT) menu-bar app for the Mac that converts, edits, compresses and downloads files with one gesture: start dragging a file (or a link from a browser), press a modifier key, and a wheel of options opens under the pointer; let go on one and the new file is saved next to the original. Made by Epoxlab LLC. macOS 13 Ventura or later, Apple silicon, about 7 MB. Everything runs on the Mac; files are never uploaded.",
        "",
        "Key facts:",
        "- Price: free. Licence: MIT. Source: https://github.com/furqan4545/yummyorange",
        "- Download: https://yummyorange.com/downloads/YummyOrange.dmg (notarized by Apple; updates itself)",
        "- The gesture: drag a file, press ⇧ Shift (Convert wheel: file formats), ⌘ Command (Tools wheel: compress, edit, trim, PDF tools) or ⌥ Option (Actions wheel: copy, AirDrop, zip, move).",
        "- Results are saved next to the original as new files; the original is never changed. New files, and every screenshot you take, hang on the Clothesline, a line of cards under the MacBook notch; new files can go on a shelf instead.",
        "- Converts images (JPG, PNG, HEIC, WebP, TIFF, AVIF, GIF, BMP, PDF), video (MP4, MOV, MKV, WebM, AVI, WMV, GIF, MP3), audio (MP3, M4A, WAV, FLAC, OGG, Opus, AIFF, WMA), PDF (to DOCX, TXT, Markdown, EPUB, PPTX, XLSX, PNG, JPG, SVG), documents (DOCX, DOC, RTF, HTML, TXT, Markdown, ODT, Pages to PDF and each other), spreadsheets (XLSX, XLS, ODS, CSV, TSV), slides (PPTX, PPT) and subtitles (SRT, VTT).",
        "- PDF tools: Edit PDF (change a line's text in place in its own font, add text), Organize pages, Merge, Split Pages, Compress, Compress to a size, Add/Remove Password, PDF/A, Extract Text (with OCR).",
        "- Image tools: Compress, Compress to a size, Resize, Crop, Annotate, Redact, Add Background, Remove background, Strip Metadata, Read QR Code, Collage, Make PDF.",
        "- Video and audio tools: frame-accurate Trim, Split, Merge, Crop, Speed, Mute, Extract Audio, Normalize, Bleep, Redact, Snapshot, Visualize.",
        "- Saves videos or their sound (MP4, MP3, M4A, WAV) from links to YouTube, X (Twitter), Instagram, TikTok and Threads: drag the address out of the browser's address bar, press ⇧ Shift, let go on a format; the file goes to Downloads. Uses yt-dlp, downloaded once with the user's consent.",
        "- Privacy: the app has no account, no analytics and sends nothing about the user or their files. The website uses PostHog analytics.",
        "",
        "## Guides",
        "",
    ]
    lines += [f"- [{g['h1']}]({SITE}/{g['slug']}): {text(g['desc'])}" for g in GUIDES]
    lines += [
        "",
        "## More",
        "",
        f"- [Home page, with live demos and questions]({SITE}/): what YummyOrange does and how the wheel works",
        f"- [Release notes]({SITE}/release-notes): every version and what changed",
        f"- [Privacy policy]({SITE}/privacy): what the app and the website do with data",
        "- [Source code on GitHub](https://github.com/furqan4545/yummyorange)",
        "",
    ]
    return "\n".join(lines)


def home_ld(page):
    """The home page's structured data: who makes it, the app itself (version from js/config.js), and its questions,
    taken from the page's own FAQ so the two never disagree."""
    config = (PUBLIC / "js" / "config.js").read_text(encoding="utf-8")
    version = re.search(r'version:\s*"([^"]+)"', config).group(1)
    faq_html = page[page.index('id="faq"'):]
    faq = [(text(q).strip(), re.sub(r"\s+", " ", text(a)).strip())
           for q, a in re.findall(r"<details[^>]*>\s*<summary[^>]*>(.*?)</summary>(.*?)</details>", faq_html, re.S)]
    org = {"@type": "Organization", "@id": f"{SITE}/#org", "name": "Epoxlab LLC", "url": "https://epoxlab.com",
           "brand": {"@type": "Brand", "name": "YummyOrange"}}
    app = {
        "@type": "SoftwareApplication", "@id": APP_ID, "name": "YummyOrange", "url": f"{SITE}/",
        "description": "A free, open-source menu-bar app for the Mac: start dragging a file (or a link from a browser), press a key, and a wheel of formats and tools opens under the pointer. Converts images, video, audio, PDFs and documents, edits PDF text, compresses, trims, and saves videos from YouTube, X, Instagram, TikTok and Threads.",
        "applicationCategory": "UtilitiesApplication", "operatingSystem": "macOS 13 Ventura or later (Apple silicon)",
        "softwareVersion": version, "fileSize": "7 MB", "downloadUrl": f"{SITE}/downloads/YummyOrange.dmg",
        "releaseNotes": f"{SITE}/release-notes", "image": f"{SITE}/assets/icon-256.webp", "screenshot": f"{SITE}/assets/og-image.jpg",
        "isAccessibleForFree": True, "license": "https://opensource.org/licenses/MIT",
        "offers": {"@type": "Offer", "price": "0", "priceCurrency": "USD"},
        "author": {"@id": f"{SITE}/#org"}, "publisher": {"@id": f"{SITE}/#org"},
        # The app's own pages elsewhere (checked 5 December 2026): its code, and its listings in two Mac app directories.
        "sameAs": ["https://github.com/furqan4545/yummyorange", "https://macnative.io/apps/yummyorange",
                   "https://www.macosmenubar.com/yummyorange"],
        "featureList": [
            "Convert images: JPG, PNG, HEIC, WebP, TIFF, AVIF, GIF, BMP, PDF",
            "Convert video: MP4, MOV, MKV, WebM, AVI, WMV, GIF, MP3",
            "Convert audio: MP3, M4A, WAV, FLAC, OGG, Opus, AIFF",
            "PDF to Word (DOCX), TXT, Markdown, EPUB, PPTX, XLSX and images",
            "Edit PDF text in the PDF's own font; organize, merge, split, compress and password-protect PDFs",
            "Compress files, or compress to a size in MB",
            "Frame-accurate video and audio trimming, splitting and merging",
            "Save videos or their sound from YouTube, X, Instagram, TikTok and Threads links",
            "Everything runs on the Mac; nothing is uploaded",
        ],
    }
    site = {"@type": "WebSite", "@id": f"{SITE}/#site", "url": f"{SITE}/", "name": "YummyOrange", "publisher": {"@id": f"{SITE}/#org"}}
    faq_page = {"@type": "FAQPage", "mainEntity": [{"@type": "Question", "name": q, "acceptedAnswer": {"@type": "Answer", "text": a}} for q, a in faq]}
    return ld({"@context": "https://schema.org", "@graph": [org, site, app, faq_page]}), len(faq)


def home_guides():
    return f"""<section class="section wrap guides-home" id="guides" aria-labelledby="guides-title">
    <header class="section-head">
      <h2 id="guides-title">Guides</h2>
    </header>
{tiles([BY_SLUG[s] for s in HOME], "    ")}    <p class="guide-all"><a href="guides">All {len(GUIDES)} guides</a></p>
  </section>"""


def update_home():
    path = PUBLIC / "index.html"
    page = path.read_text(encoding="utf-8")
    data, n = home_ld(page)
    page = re.sub(r"<!-- ld:start \(tools/make-guides.py\) -->.*?<!-- ld:end -->",
                  lambda _: f"<!-- ld:start (tools/make-guides.py) -->{data}<!-- ld:end -->", page, flags=re.S)
    page = re.sub(r"<!-- guides:start \(tools/make-guides.py\) -->.*?<!-- guides:end -->",
                  lambda _: f"<!-- guides:start (tools/make-guides.py) -->\n  {home_guides()}\n  <!-- guides:end -->", page, flags=re.S)
    path.write_text(page, encoding="utf-8")
    return n


def check():
    """Stops before writing anything if a guide points at something that isn't there."""
    problems = []
    for g in GUIDES:
        s = g["slug"]
        if g["group"] not in GROUPS: problems.append(f"{s}: group {g['group']!r} isn't in GROUPS")
        if s not in TILE and not g.get("tile"): problems.append(f"{s}: no tile name (TILE, or the guide's \"tile\")")
        problems += [f"{s}: related {r!r} isn't a guide" for r in g["related"] if r not in BY_SLUG or r == s]
        for f in (f"{preview(g)}.webp", f"{preview(g)}-dark.webp"):
            if not (PUBLIC / "assets" / "guides" / f).exists(): problems.append(f"{s}: no assets/guides/{f}")
        # Long ones still work; search results just cut them short. New guides should stay inside these.
        if len(g["title"]) > 65 or len(g["desc"]) > 170:
            print(f"note: {s}: title {len(g['title'])} and description {len(g['desc'])} characters (results show about 60 and 155)")
    problems += [f"HOME: {h!r} isn't a guide" for h in HOME if h not in BY_SLUG]
    if problems:
        raise SystemExit("make-guides: nothing written\n  " + "\n  ".join(problems))


def main():
    check()
    for g in GUIDES:
        (PUBLIC / f"{g['slug']}.html").write_text(guide_page(g), encoding="utf-8")
    (PUBLIC / "guides.html").write_text(hub_page(), encoding="utf-8")
    (PUBLIC / "sitemap.xml").write_text(sitemap(), encoding="utf-8")
    (PUBLIC / "robots.txt").write_text(ROBOTS, encoding="utf-8")
    (PUBLIC / "llms.txt").write_text(llms_txt(), encoding="utf-8")
    questions = update_home()
    print(f"wrote {len(GUIDES)} guides, guides.html, sitemap.xml, robots.txt, llms.txt; home page: guides list and structured data ({questions} questions)")


if __name__ == "__main__":
    main()
