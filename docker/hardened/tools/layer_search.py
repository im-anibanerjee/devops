"""
layer_search.py: look for a text inside every layer of a saved image.

usage: docker save IMAGE -o image.tar && python3 layer_search.py image.tar TEXT
a saved image is a tar file that holds one tar file (a blob) per layer, so the search opens each blob
"""
import io
import sys
import tarfile

archive, needle = sys.argv[1], sys.argv[2].encode()
outer = tarfile.open(archive)
for member in outer.getmembers():
    if not member.isfile() or not member.name.startswith("blobs/sha256/") or member.size < 100:
        continue
    data = outer.extractfile(member).read()
    try:
        layer = tarfile.open(fileobj=io.BytesIO(data))
        names = layer.getnames()
    except tarfile.TarError:
        continue
    for entry in layer.getmembers():
        if entry.isfile():
            content = layer.extractfile(entry).read()
            if needle in content:
                print(f"found in layer {member.name[13:25]}...  file /{entry.name}  content: {content.decode().strip()}")
