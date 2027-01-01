"""What the app does not read of a MusicXML file, left out of the files that it gets (make-pieces.py, sight-reading/make-wholes.py)."""
LEFT = ("print", "defaults", "credit", "lyric", "harmony", "encoding", "supports", "stem")


def lean(root):
    """Takes places on the page, sounds and breaks out of a score, which stays as it is otherwise."""
    for parent in root.iter():
        for child in list(parent):
            if child.tag in LEFT:
                parent.remove(child)
        for key in [k for k in parent.attrib if k.startswith(("default-", "relative-", "font-")) or k in ("width", "color", "placement", "bracket")]:
            del parent.attrib[key]
        if parent.text and not parent.text.strip():
            parent.text = None
        parent.tail = None
    return root
