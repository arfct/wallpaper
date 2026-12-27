"""Builds and signs the shortcut that sets the wallpaper on iPhone.

It has two actions: the app's Make Wallpaper, and Apple's Set Wallpaper Photo
with the first one's picture. Run on a Mac: signing uses Apple's `shortcuts`
command.

    python3 tools/shortcut.py
"""

import plistlib
import subprocess
import tempfile
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "apple/Wallpaper/Phone/Artifact Wallpaper.shortcut"
PICTURE = "5B0C5B63-7C0A-4B7E-9A53-0C6E2C1D7A11"
APP = {"TeamIdentifier": "TVA9Z8LD95", "BundleIdentifier": "com.artifact.wallpaper", "Name": "Artifact Wallpaper", "AppIntentIdentifier": "MakeWallpaper"}

ACTIONS = [
    {
        "WFWorkflowActionIdentifier": "com.artifact.wallpaper.MakeWallpaper",
        "WFWorkflowActionParameters": {"UUID": PICTURE, "AppIntentDescriptor": APP},
    },
    {
        "WFWorkflowActionIdentifier": "is.workflow.actions.wallpaper.set",
        "WFWorkflowActionParameters": {
            "WFInput": {
                "Value": {"OutputUUID": PICTURE, "Type": "ActionOutput", "OutputName": "Make Wallpaper"},
                "WFSerializationType": "WFTextTokenAttachment",
            },
            "WFWallpaperLocation": ["Lock Screen", "Home Screen"],
            "WFWallpaperShowPreview": False,
            # The picture is already the display's size.
            "WFWallpaperSmartCrop": False,
            # On, iOS blurs the Home Screen.
            "WFWallpaperLegibilityBlur": False,
        },
    },
]

WORKFLOW = {
    "WFWorkflowActions": ACTIONS,
    "WFWorkflowClientVersion": "3600.0.0",
    "WFWorkflowMinimumClientVersion": 900,
    "WFWorkflowMinimumClientVersionString": "900",
    "WFWorkflowIcon": {"WFWorkflowIconStartColor": 255, "WFWorkflowIconGlyphNumber": 59749},
    "WFWorkflowHasShortcutInputVariables": False,
    "WFWorkflowImportQuestions": [],
    "WFWorkflowInputContentItemClasses": [],
    "WFWorkflowOutputContentItemClasses": [],
    "WFWorkflowTypes": [],
}

with tempfile.TemporaryDirectory() as folder:
    unsigned = Path(folder) / "unsigned.shortcut"
    unsigned.write_bytes(plistlib.dumps(WORKFLOW, fmt=plistlib.FMT_BINARY))
    subprocess.run(["shortcuts", "sign", "--mode", "anyone", "--input", unsigned, "--output", OUT], check=True)
OUT.chmod(0o644)
print(f"{OUT.name}: {OUT.stat().st_size} bytes")
