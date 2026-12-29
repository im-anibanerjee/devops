# 26 artifactory fundamentals: solved practice questions
# every question is small and runs on its own, with bash, python3, pip and curl
# no docker and no artifactory are needed: each question rebuilds one small idea of an artifact repository with real shell and python
# the idea of each question: checksums, reproducible files, checksum-based storage, a generic repository, a pypi index, dependency confusion, retention with garbage collection, permission targets
# questions 4, 5 and 6 start small servers on the local ports 21710, 21711, 21712 and 21713, change them if they are taken
# the wheels in questions 5 and 6 are written by a ten-line python helper, so no build tool is needed
# the multi-line blocks written as : <<'NOTES' are shell comments, the same job the triple-quote notes do in the python practice files
# each question builds its own small folder under /tmp, so this file stands alone
# the passwords in this file are made up for the test
# the outputs were printed when each question was run for real, times and ids will differ on your machine

#1. print the md5, sha1 and sha256 of a small file, change one character, and print them again.
# make a file and print its three checksums
rm -rf /tmp/p17-1 && mkdir -p /tmp/p17-1 && cd /tmp/p17-1
printf 'accounts-api 1.0.0\n' > file.txt
md5sum file.txt; sha1sum file.txt; sha256sum file.txt
# change one character and print them again
cd /tmp/p17-1 && printf 'accounts-api 1.0.1\n' > file.txt
md5sum file.txt; sha1sum file.txt; sha256sum file.txt
# clean up
rm -rf /tmp/p17-1; echo cleaned
: <<'NOTES'
a checksum is a short fixed-size fingerprint of the bytes of a file
artifactory stores sha1, sha256 and md5 for every file it holds, and a client can compare them after a download
changing one character changes the whole fingerprint, not a part of it, so a corrupted or swapped file is easy to see
the three tools print the same kind of line, the hash and then the file name
md5 and sha1 are kept for compatibility with old clients, sha256 is the one to trust for security

try_it_out 1: make a file and print its three checksums
    command:
        rm -rf /tmp/p17-1 && mkdir -p /tmp/p17-1 && cd /tmp/p17-1
        printf 'accounts-api 1.0.0\n' > file.txt
        md5sum file.txt; sha1sum file.txt; sha256sum file.txt
    output:
        c5f3a5556f07be6c4fd3788829967cbf  file.txt
        53413165c670f2f879e267566b5de7b366933a37  file.txt
        b3ac09a3f0ec9748d287203702273f7a0090c92848973d0c47277e78922c34ba  file.txt

try_it_out 2: change one character and print them again
    command:
        cd /tmp/p17-1 && printf 'accounts-api 1.0.1\n' > file.txt
        md5sum file.txt; sha1sum file.txt; sha256sum file.txt
    output:
        771afbee4f55b5e23233115aa39de21c  file.txt
        aa367497e6a5384ee61a13f1a0899716628fe3df  file.txt
        3ffd93aeb22b62b0624b3b4e36abafaa4bf981239f7ae2acd9b283060f28878c  file.txt

try_it_out 3: clean up
    command:
        rm -rf /tmp/p17-1; echo cleaned
    output:
        cleaned
NOTES

#2. write the same zip file twice, once with the clock and once with a fixed time, and compare the hashes.
# write the builder
rm -rf /tmp/p17-2 && mkdir -p /tmp/p17-2 && cd /tmp/p17-2
cat > build.py <<'X'
import sys, os, zipfile, hashlib
mode = sys.argv[1]
open("app.txt", "w").write("accounts-api 1.0.0\n")
if mode == "fixed":
    os.utime("app.txt", (1700000000, 1700000000))
with zipfile.ZipFile("out.zip", "w") as z:
    z.write("app.txt")
print(mode, hashlib.sha256(open("out.zip", "rb").read()).hexdigest()[:16])
X
echo written
# build twice with the clock
cd /tmp/p17-2 && python3 build.py clock && sleep 3 && python3 build.py clock
# build twice with a fixed time
cd /tmp/p17-2 && python3 build.py fixed && sleep 3 && python3 build.py fixed
# clean up
rm -rf /tmp/p17-2; echo cleaned
: <<'NOTES'
a zip file stores the modification time of every file inside it, so the same content with a new time is a different file
the first run lets the clock decide: the input file is touched again between the two builds, and the two hashes differ
the second run writes a fixed time into the zip entry, and the two hashes are the same
this is why a rebuilt package has a new checksum and cannot replace the old one in a repository that refuses overwrites
the pause of three seconds is there because a zip stores seconds in two-second steps

try_it_out 1: write the builder
    command:
        rm -rf /tmp/p17-2 && mkdir -p /tmp/p17-2 && cd /tmp/p17-2
        cat > build.py <<'X'
        import sys, os, zipfile, hashlib
        mode = sys.argv[1]
        open("app.txt", "w").write("accounts-api 1.0.0\n")
        if mode == "fixed":
            os.utime("app.txt", (1700000000, 1700000000))
        with zipfile.ZipFile("out.zip", "w") as z:
            z.write("app.txt")
        print(mode, hashlib.sha256(open("out.zip", "rb").read()).hexdigest()[:16])
        X
        echo written
    output:
        written

try_it_out 2: build twice with the clock
    command:
        cd /tmp/p17-2 && python3 build.py clock && sleep 3 && python3 build.py clock
    output:
        clock 845be8120ed32115
        clock 7649cc3adcfd9b76

try_it_out 3: build twice with a fixed time
    command:
        cd /tmp/p17-2 && python3 build.py fixed && sleep 3 && python3 build.py fixed
    output:
        fixed 9bfa6001b696f51b
        fixed 9bfa6001b696f51b

try_it_out 4: clean up
    command:
        rm -rf /tmp/p17-2; echo cleaned
    output:
        cleaned
NOTES

#3. write a 16-line blob store keyed by sha1, deploy three files (two with the same bytes), and count blobs and rows.
# write the store
rm -rf /tmp/p17-3 && mkdir -p /tmp/p17-3 && cd /tmp/p17-3
cat > store.py <<'X'
import hashlib, json, os, sys
BLOBS, INDEX = "blobs", "index.json"
os.makedirs(BLOBS, exist_ok=True)
index = json.load(open(INDEX)) if os.path.exists(INDEX) else {}
def deploy(path, data):
    sha1 = hashlib.sha1(data).hexdigest()
    blob = os.path.join(BLOBS, sha1)
    if not os.path.exists(blob):
        open(blob, "wb").write(data)
    index[path] = sha1
    json.dump(index, open(INDEX, "w"), indent=1)
    return sha1
if __name__ == "__main__":
    for path, text in [("libs/a.txt", "one"), ("libs/b.txt", "two"), ("backup/a-copy.txt", "one")]:
        print(path, "->", deploy(path, text.encode())[:12])
    print("rows:", len(index), "blobs:", len(os.listdir(BLOBS)))
X
python3 store.py
# look at the folder and the index
cd /tmp/p17-3 && ls blobs | cut -c1-12 && cut -c1-60 index.json
# clean up
rm -rf /tmp/p17-3; echo cleaned
: <<'NOTES'
a blob is a stored file named by its own sha1, so the name is computed from the bytes
a row is one path in the repository, it records which sha1 it points to
three paths were deployed but only two blobs exist, because the same bytes are stored once
this is the idea behind artifactory checksum-based storage, copy and move only change rows
the real product keeps rows in a database and blobs in a filestore, here they are a json file and a folder

try_it_out 1: write the store
    command:
        rm -rf /tmp/p17-3 && mkdir -p /tmp/p17-3 && cd /tmp/p17-3
        cat > store.py <<'X'
        import hashlib, json, os, sys
        BLOBS, INDEX = "blobs", "index.json"
        os.makedirs(BLOBS, exist_ok=True)
        index = json.load(open(INDEX)) if os.path.exists(INDEX) else {}
        def deploy(path, data):
            sha1 = hashlib.sha1(data).hexdigest()
            blob = os.path.join(BLOBS, sha1)
            if not os.path.exists(blob):
                open(blob, "wb").write(data)
            index[path] = sha1
            json.dump(index, open(INDEX, "w"), indent=1)
            return sha1
        if __name__ == "__main__":
            for path, text in [("libs/a.txt", "one"), ("libs/b.txt", "two"), ("backup/a-copy.txt", "one")]:
                print(path, "->", deploy(path, text.encode())[:12])
            print("rows:", len(index), "blobs:", len(os.listdir(BLOBS)))
        X
        python3 store.py
    output:
        libs/a.txt -> fe05bcdcdc49
        libs/b.txt -> ad782ecdac77
        backup/a-copy.txt -> fe05bcdcdc49
        rows: 3 blobs: 2

try_it_out 2: look at the folder and the index
    command:
        cd /tmp/p17-3 && ls blobs | cut -c1-12 && cut -c1-60 index.json
    output:
        ad782ecdac77
        fe05bcdcdc49
        {
         "libs/a.txt": "fe05bcdcdc4928012781a5f1a2a77cbb5398e106",
         "libs/b.txt": "ad782ecdac770fc6eb9a62e44f90873fb97fb26b",
         "backup/a-copy.txt": "fe05bcdcdc4928012781a5f1a2a77cbb5398e
        }

try_it_out 3: clean up
    command:
        rm -rf /tmp/p17-3; echo cleaned
    output:
        cleaned
NOTES

#4. start a 21-line http server that accepts PUT, refuses to overwrite, and answers GET with a checksum header.
# write the server
rm -rf /tmp/p17-4 && mkdir -p /tmp/p17-4 && cd /tmp/p17-4
cat > repo.py <<'X'
import hashlib, os
from http.server import BaseHTTPRequestHandler, HTTPServer
ROOT = "store"
class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def reply(self, code, body=b"", extra=None):
        self.send_response(code)
        for k, v in (extra or {}).items(): self.send_header(k, v)
        self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
    def do_PUT(self):
        p = os.path.join(ROOT, self.path.lstrip("/"))
        data = self.rfile.read(int(self.headers["Content-Length"]))
        if os.path.exists(p): return self.reply(403, b"overwrite refused\n")
        os.makedirs(os.path.dirname(p), exist_ok=True); open(p, "wb").write(data)
        self.reply(201, b"stored\n", {"X-Checksum-Sha1": hashlib.sha1(data).hexdigest()})
    def do_GET(self):
        p = os.path.join(ROOT, self.path.lstrip("/"))
        if not os.path.exists(p): return self.reply(404, b"not found\n")
        data = open(p, "rb").read()
        self.reply(200, data, {"X-Checksum-Sha1": hashlib.sha1(data).hexdigest()})
HTTPServer(("127.0.0.1", 21710), H).serve_forever()
X
wc -l repo.py
# start it
cd /tmp/p17-4; setsid nohup python3 repo.py > server.log 2>&1 < /dev/null & echo $! > /tmp/p17-4.pid; sleep 1; echo started
# put a file, then put it again
cd /tmp/p17-4 && printf 'accounts-api 1.0.0\n' > a.txt
curl -s -o /dev/null -w "first put: %{http_code}\n" -T a.txt http://127.0.0.1:21710/libs/a.txt
curl -s -w "second put: %{http_code}\n" -T a.txt http://127.0.0.1:21710/libs/a.txt
# get it and compare the checksum
cd /tmp/p17-4 && curl -s -D headers.txt -o got.txt http://127.0.0.1:21710/libs/a.txt; grep -i x-checksum-sha1 headers.txt | tr -d '\r'; sha1sum got.txt
# ask for a missing path
cd /tmp/p17-4; curl -s -w "status: %{http_code}\n" http://127.0.0.1:21710/libs/none.txt
# stop the server and clean up
kill $(cat /tmp/p17-4.pid); sleep 1; rm -rf /tmp/p17-4 /tmp/p17-4.pid; echo cleaned
: <<'NOTES'
this is a generic repository in miniature: a path, a PUT to store, a GET to read
the first PUT answers 201, the second PUT of the same path answers 403, overwriting is refused the way a release repository refuses it
the GET answer carries X-Checksum-Sha1, and a client can compare it with the sha1 of the file it received
sha1sum of the downloaded file prints the same value as the header, so the download is verified
the server runs on port 21710 and is stopped by its process id at the end

try_it_out 1: write the server
    command:
        rm -rf /tmp/p17-4 && mkdir -p /tmp/p17-4 && cd /tmp/p17-4
        cat > repo.py <<'X'
        import hashlib, os
        from http.server import BaseHTTPRequestHandler, HTTPServer
        ROOT = "store"
        class H(BaseHTTPRequestHandler):
            def log_message(self, *a): pass
            def reply(self, code, body=b"", extra=None):
                self.send_response(code)
                for k, v in (extra or {}).items(): self.send_header(k, v)
                self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
            def do_PUT(self):
                p = os.path.join(ROOT, self.path.lstrip("/"))
                data = self.rfile.read(int(self.headers["Content-Length"]))
                if os.path.exists(p): return self.reply(403, b"overwrite refused\n")
                os.makedirs(os.path.dirname(p), exist_ok=True); open(p, "wb").write(data)
                self.reply(201, b"stored\n", {"X-Checksum-Sha1": hashlib.sha1(data).hexdigest()})
            def do_GET(self):
                p = os.path.join(ROOT, self.path.lstrip("/"))
                if not os.path.exists(p): return self.reply(404, b"not found\n")
                data = open(p, "rb").read()
                self.reply(200, data, {"X-Checksum-Sha1": hashlib.sha1(data).hexdigest()})
        HTTPServer(("127.0.0.1", 21710), H).serve_forever()
        X
        wc -l repo.py
    output:
        21 repo.py

try_it_out 2: start it
    command:
        cd /tmp/p17-4; setsid nohup python3 repo.py > server.log 2>&1 < /dev/null & echo $! > /tmp/p17-4.pid; sleep 1; echo started
    output:
        started

try_it_out 3: put a file, then put it again
    command:
        cd /tmp/p17-4 && printf 'accounts-api 1.0.0\n' > a.txt
        curl -s -o /dev/null -w "first put: %{http_code}\n" -T a.txt http://127.0.0.1:21710/libs/a.txt
        curl -s -w "second put: %{http_code}\n" -T a.txt http://127.0.0.1:21710/libs/a.txt
    output:
        first put: 201
        overwrite refused
        second put: 403

try_it_out 4: get it and compare the checksum
    command:
        cd /tmp/p17-4 && curl -s -D headers.txt -o got.txt http://127.0.0.1:21710/libs/a.txt; grep -i x-checksum-sha1 headers.txt | tr -d '\r'; sha1sum got.txt
    output:
        X-Checksum-Sha1: 53413165c670f2f879e267566b5de7b366933a37
        53413165c670f2f879e267566b5de7b366933a37  got.txt

try_it_out 5: ask for a missing path
    command:
        cd /tmp/p17-4; curl -s -w "status: %{http_code}\n" http://127.0.0.1:21710/libs/none.txt
    output:
        not found
        status: 404

try_it_out 6: stop the server and clean up
    command:
        kill $(cat /tmp/p17-4.pid); sleep 1; rm -rf /tmp/p17-4 /tmp/p17-4.pid; echo cleaned
    output:
        cleaned
NOTES

#5. build a wheel, serve it as a simple index with http.server, and install it with pip --index-url.
# write the two helpers and build the wheel
rm -rf /tmp/p17-5 && mkdir -p /tmp/p17-5 && cd /tmp/p17-5
cat > mkwheel.py <<'X'
import sys, zipfile, hashlib, base64
name, ver, src, out = sys.argv[1:5]
d = f"{name}-{ver}.dist-info"
files = {f"{name}/__init__.py": f'SOURCE = "{src}"\n',
         f"{d}/METADATA": f"Metadata-Version: 2.1\nName: {name}\nVersion: {ver}\n",
         f"{d}/WHEEL": "Wheel-Version: 1.0\nGenerator: hand\nRoot-Is-Purelib: true\nTag: py3-none-any\n"}
rec = "".join(f"{p},sha256={base64.urlsafe_b64encode(hashlib.sha256(t.encode()).digest()).rstrip(b'=').decode()},{len(t)}\n" for p, t in files.items())
files[f"{d}/RECORD"] = rec + f"{d}/RECORD,,\n"
with zipfile.ZipFile(f"{out}/{name}-{ver}-py3-none-any.whl", "w") as z:
    for p, t in files.items():
        z.writestr(zipfile.ZipInfo(p, (2023, 11, 14, 22, 13, 20)), t)
X
cat > mkindex.py <<'X'
import sys, os
d = sys.argv[1]
os.makedirs(f"{d}/simple/accounts-utils", exist_ok=True)
links = "".join(f'<a href="../../{f}">{f}</a><br>\n' for f in sorted(os.listdir(d)) if f.endswith(".whl"))
open(f"{d}/simple/accounts-utils/index.html", "w").write(f"<html><body>\n{links}</body></html>\n")
X
mkdir -p www && python3 mkwheel.py accounts_utils 1.0.0 "internal index" www && python3 mkindex.py www && find www -type f | sort
# serve it
cd /tmp/p17-5; setsid nohup python3 -m http.server 21711 --bind 127.0.0.1 --directory www > server.log 2>&1 < /dev/null & echo $! > /tmp/p17-5.pid; sleep 1; echo started
# install from it with pip
cd /tmp/p17-5; pip install -q --no-cache-dir --no-deps --target site --index-url http://127.0.0.1:21711/simple/ accounts-utils 2>&1 | grep -v -i "notice\|warning"; ls site
# import it
cd /tmp/p17-5; PYTHONPATH=site python3 -c "import accounts_utils; print(accounts_utils.SOURCE)"
# stop the server and clean up
kill $(cat /tmp/p17-5.pid); sleep 1; cd /tmp; rm -rf /tmp/p17-5 /tmp/p17-5.pid; echo cleaned
: <<'NOTES'
a pypi repository is a web folder with a page per package, the page lists links to the files, and pip reads that page
pip --index-url replaces the default index, so pip asks only your own server
mkwheel.py writes a real wheel (a zip with a package folder and a dist-info folder), mkindex.py writes the page
pip install --target puts the package in a folder and leaves your python alone
the python line at the end imports the package and prints its marker text, which proves the file came from this index
the server runs on port 21711 and is stopped by its process id at the end

try_it_out 1: write the two helpers and build the wheel
    command:
        rm -rf /tmp/p17-5 && mkdir -p /tmp/p17-5 && cd /tmp/p17-5
        cat > mkwheel.py <<'X'
        import sys, zipfile, hashlib, base64
        name, ver, src, out = sys.argv[1:5]
        d = f"{name}-{ver}.dist-info"
        files = {f"{name}/__init__.py": f'SOURCE = "{src}"\n',
                 f"{d}/METADATA": f"Metadata-Version: 2.1\nName: {name}\nVersion: {ver}\n",
                 f"{d}/WHEEL": "Wheel-Version: 1.0\nGenerator: hand\nRoot-Is-Purelib: true\nTag: py3-none-any\n"}
        rec = "".join(f"{p},sha256={base64.urlsafe_b64encode(hashlib.sha256(t.encode()).digest()).rstrip(b'=').decode()},{len(t)}\n" for p, t in files.items())
        files[f"{d}/RECORD"] = rec + f"{d}/RECORD,,\n"
        with zipfile.ZipFile(f"{out}/{name}-{ver}-py3-none-any.whl", "w") as z:
            for p, t in files.items():
                z.writestr(zipfile.ZipInfo(p, (2023, 11, 14, 22, 13, 20)), t)
        X
        cat > mkindex.py <<'X'
        import sys, os
        d = sys.argv[1]
        os.makedirs(f"{d}/simple/accounts-utils", exist_ok=True)
        links = "".join(f'<a href="../../{f}">{f}</a><br>\n' for f in sorted(os.listdir(d)) if f.endswith(".whl"))
        open(f"{d}/simple/accounts-utils/index.html", "w").write(f"<html><body>\n{links}</body></html>\n")
        X
        mkdir -p www && python3 mkwheel.py accounts_utils 1.0.0 "internal index" www && python3 mkindex.py www && find www -type f | sort
    output:
        www/accounts_utils-1.0.0-py3-none-any.whl
        www/simple/accounts-utils/index.html

try_it_out 2: serve it
    command:
        cd /tmp/p17-5; setsid nohup python3 -m http.server 21711 --bind 127.0.0.1 --directory www > server.log 2>&1 < /dev/null & echo $! > /tmp/p17-5.pid; sleep 1; echo started
    output:
        started

try_it_out 3: install from it with pip
    command:
        cd /tmp/p17-5; pip install -q --no-cache-dir --no-deps --target site --index-url http://127.0.0.1:21711/simple/ accounts-utils 2>&1 | grep -v -i "notice\|warning"; ls site
    output:
        accounts_utils
        accounts_utils-1.0.0.dist-info

try_it_out 4: import it
    command:
        cd /tmp/p17-5; PYTHONPATH=site python3 -c "import accounts_utils; print(accounts_utils.SOURCE)"
    output:
        internal index

try_it_out 5: stop the server and clean up
    command:
        kill $(cat /tmp/p17-5.pid); sleep 1; cd /tmp; rm -rf /tmp/p17-5 /tmp/p17-5.pid; echo cleaned
    output:
        cleaned
NOTES

#6. serve two indexes with the same package name and different versions and reproduce dependency confusion with --extra-index-url.
# write the helpers and the two indexes
rm -rf /tmp/p17-6 && mkdir -p /tmp/p17-6 && cd /tmp/p17-6
cat > mkwheel.py <<'X'
import sys, zipfile, hashlib, base64
name, ver, src, out = sys.argv[1:5]
d = f"{name}-{ver}.dist-info"
files = {f"{name}/__init__.py": f'SOURCE = "{src}"\n',
         f"{d}/METADATA": f"Metadata-Version: 2.1\nName: {name}\nVersion: {ver}\n",
         f"{d}/WHEEL": "Wheel-Version: 1.0\nGenerator: hand\nRoot-Is-Purelib: true\nTag: py3-none-any\n"}
rec = "".join(f"{p},sha256={base64.urlsafe_b64encode(hashlib.sha256(t.encode()).digest()).rstrip(b'=').decode()},{len(t)}\n" for p, t in files.items())
files[f"{d}/RECORD"] = rec + f"{d}/RECORD,,\n"
with zipfile.ZipFile(f"{out}/{name}-{ver}-py3-none-any.whl", "w") as z:
    for p, t in files.items():
        z.writestr(zipfile.ZipInfo(p, (2023, 11, 14, 22, 13, 20)), t)
X
cat > mkindex.py <<'X'
import sys, os
d = sys.argv[1]
os.makedirs(f"{d}/simple/accounts-utils", exist_ok=True)
links = "".join(f'<a href="../../{f}">{f}</a><br>\n' for f in sorted(os.listdir(d)) if f.endswith(".whl"))
open(f"{d}/simple/accounts-utils/index.html", "w").write(f"<html><body>\n{links}</body></html>\n")
X
mkdir -p internal public
python3 mkwheel.py accounts_utils 1.0.0 "internal index" internal && python3 mkindex.py internal
python3 mkwheel.py accounts_utils 99.0.0 "public index, an outsider published this name" public && python3 mkindex.py public
find internal public -name '*.whl' | sort
# serve both
cd /tmp/p17-6; setsid nohup python3 -m http.server 21712 --bind 127.0.0.1 --directory internal > s1.log 2>&1 < /dev/null & echo $! > /tmp/p17-6a.pid
setsid nohup python3 -m http.server 21713 --bind 127.0.0.1 --directory public > s2.log 2>&1 < /dev/null & echo $! > /tmp/p17-6b.pid
sleep 1; echo started
# install from the internal index only
cd /tmp/p17-6; rm -rf site && pip install -q --no-cache-dir --no-deps --target site --index-url http://127.0.0.1:21712/simple/ accounts-utils 2>&1 | grep -v -i "notice\|warning"; ls site | grep dist-info; PYTHONPATH=site python3 -c "import accounts_utils; print(accounts_utils.SOURCE)"
# install with the public index added as an extra
cd /tmp/p17-6; rm -rf site && pip install -q --no-cache-dir --no-deps --target site --index-url http://127.0.0.1:21712/simple/ --extra-index-url http://127.0.0.1:21713/simple/ accounts-utils 2>&1 | grep -v -i "notice\|warning"; ls site | grep dist-info; PYTHONPATH=site python3 -c "import accounts_utils; print(accounts_utils.SOURCE)"
# pin the version
cd /tmp/p17-6; rm -rf site && pip install -q --no-cache-dir --no-deps --target site --index-url http://127.0.0.1:21712/simple/ --extra-index-url http://127.0.0.1:21713/simple/ 'accounts-utils==1.0.0' 2>&1 | grep -v -i "notice\|warning"; ls site | grep dist-info; PYTHONPATH=site python3 -c "import accounts_utils; print(accounts_utils.SOURCE)"
# stop both servers and clean up
kill $(cat /tmp/p17-6a.pid) $(cat /tmp/p17-6b.pid); sleep 1; cd /tmp; rm -rf /tmp/p17-6 /tmp/p17-6a.pid /tmp/p17-6b.pid; echo cleaned
: <<'NOTES'
the internal index holds accounts-utils 1.0.0, the public index holds an outsider's accounts-utils 99.0.0
with only the internal index pip installs 1.0.0, as wanted
with --extra-index-url pip looks at both indexes and takes the highest version, so the outsider's 99.0.0 wins
a pin to ==1.0.0 hides the problem for one package, but only a virtual repository that decides the order protects all names
this is why artifactory offers a virtual repository: one url, a fixed order, and the remote cache behind it
the servers run on ports 21712 and 21713 and are stopped by their process ids at the end

try_it_out 1: write the helpers and the two indexes
    command:
        rm -rf /tmp/p17-6 && mkdir -p /tmp/p17-6 && cd /tmp/p17-6
        cat > mkwheel.py <<'X'
        import sys, zipfile, hashlib, base64
        name, ver, src, out = sys.argv[1:5]
        d = f"{name}-{ver}.dist-info"
        files = {f"{name}/__init__.py": f'SOURCE = "{src}"\n',
                 f"{d}/METADATA": f"Metadata-Version: 2.1\nName: {name}\nVersion: {ver}\n",
                 f"{d}/WHEEL": "Wheel-Version: 1.0\nGenerator: hand\nRoot-Is-Purelib: true\nTag: py3-none-any\n"}
        rec = "".join(f"{p},sha256={base64.urlsafe_b64encode(hashlib.sha256(t.encode()).digest()).rstrip(b'=').decode()},{len(t)}\n" for p, t in files.items())
        files[f"{d}/RECORD"] = rec + f"{d}/RECORD,,\n"
        with zipfile.ZipFile(f"{out}/{name}-{ver}-py3-none-any.whl", "w") as z:
            for p, t in files.items():
                z.writestr(zipfile.ZipInfo(p, (2023, 11, 14, 22, 13, 20)), t)
        X
        cat > mkindex.py <<'X'
        import sys, os
        d = sys.argv[1]
        os.makedirs(f"{d}/simple/accounts-utils", exist_ok=True)
        links = "".join(f'<a href="../../{f}">{f}</a><br>\n' for f in sorted(os.listdir(d)) if f.endswith(".whl"))
        open(f"{d}/simple/accounts-utils/index.html", "w").write(f"<html><body>\n{links}</body></html>\n")
        X
        mkdir -p internal public
        python3 mkwheel.py accounts_utils 1.0.0 "internal index" internal && python3 mkindex.py internal
        python3 mkwheel.py accounts_utils 99.0.0 "public index, an outsider published this name" public && python3 mkindex.py public
        find internal public -name '*.whl' | sort
    output:
        internal/accounts_utils-1.0.0-py3-none-any.whl
        public/accounts_utils-99.0.0-py3-none-any.whl

try_it_out 2: serve both
    command:
        cd /tmp/p17-6; setsid nohup python3 -m http.server 21712 --bind 127.0.0.1 --directory internal > s1.log 2>&1 < /dev/null & echo $! > /tmp/p17-6a.pid
        setsid nohup python3 -m http.server 21713 --bind 127.0.0.1 --directory public > s2.log 2>&1 < /dev/null & echo $! > /tmp/p17-6b.pid
        sleep 1; echo started
    output:
        started

try_it_out 3: install from the internal index only
    command:
        cd /tmp/p17-6; rm -rf site && pip install -q --no-cache-dir --no-deps --target site --index-url http://127.0.0.1:21712/simple/ accounts-utils 2>&1 | grep -v -i "notice\|warning"; ls site | grep dist-info; PYTHONPATH=site python3 -c "import accounts_utils; print(accounts_utils.SOURCE)"
    output:
        accounts_utils-1.0.0.dist-info
        internal index

try_it_out 4: install with the public index added as an extra
    command:
        cd /tmp/p17-6; rm -rf site && pip install -q --no-cache-dir --no-deps --target site --index-url http://127.0.0.1:21712/simple/ --extra-index-url http://127.0.0.1:21713/simple/ accounts-utils 2>&1 | grep -v -i "notice\|warning"; ls site | grep dist-info; PYTHONPATH=site python3 -c "import accounts_utils; print(accounts_utils.SOURCE)"
    output:
        accounts_utils-99.0.0.dist-info
        public index, an outsider published this name

try_it_out 5: pin the version
    command:
        cd /tmp/p17-6; rm -rf site && pip install -q --no-cache-dir --no-deps --target site --index-url http://127.0.0.1:21712/simple/ --extra-index-url http://127.0.0.1:21713/simple/ 'accounts-utils==1.0.0' 2>&1 | grep -v -i "notice\|warning"; ls site | grep dist-info; PYTHONPATH=site python3 -c "import accounts_utils; print(accounts_utils.SOURCE)"
    output:
        accounts_utils-1.0.0.dist-info
        internal index

try_it_out 6: stop both servers and clean up
    command:
        kill $(cat /tmp/p17-6a.pid) $(cat /tmp/p17-6b.pid); sleep 1; cd /tmp; rm -rf /tmp/p17-6 /tmp/p17-6a.pid /tmp/p17-6b.pid; echo cleaned
    output:
        cleaned
NOTES

#7. keep the last 2 of 5 versions with a retention rule, then run garbage collection and count the files.
# write the demo
rm -rf /tmp/p17-7 && mkdir -p /tmp/p17-7 && cd /tmp/p17-7
cat > demo.py <<'X'
import hashlib, os
os.makedirs("blobs")
rows = {}
for v in range(1, 6):
    data = f"build {v}".encode()
    sha = hashlib.sha1(data).hexdigest()
    open(f"blobs/{sha}", "wb").write(data)
    rows[f"accounts-api/{v}"] = sha
print("deployed rows:", len(rows), "files:", len(os.listdir("blobs")))
keep = sorted(rows, key=lambda p: int(p.split("/")[1]))[-2:]
rows = {p: s for p, s in rows.items() if p in keep}
print("retention keeps:", ", ".join(sorted(rows)))
print("after retention rows:", len(rows), "files:", len(os.listdir("blobs")))
used = set(rows.values())
for f in os.listdir("blobs"):
    if f not in used:
        os.remove(f"blobs/{f}")
print("after garbage collection rows:", len(rows), "files:", len(os.listdir("blobs")))
X
python3 demo.py
# clean up
rm -rf /tmp/p17-7; echo cleaned
: <<'NOTES'
retention removes rows: it decides which versions are no longer listed
garbage collection removes files: it deletes only the blobs that no row points to
after retention the folder still holds five files, the space is not freed yet
after garbage collection it holds two files, the two that the kept rows point to
in the real product the order is the same, delete the references first, free the bytes at the next garbage collection run

try_it_out 1: write the demo
    command:
        rm -rf /tmp/p17-7 && mkdir -p /tmp/p17-7 && cd /tmp/p17-7
        cat > demo.py <<'X'
        import hashlib, os
        os.makedirs("blobs")
        rows = {}
        for v in range(1, 6):
            data = f"build {v}".encode()
            sha = hashlib.sha1(data).hexdigest()
            open(f"blobs/{sha}", "wb").write(data)
            rows[f"accounts-api/{v}"] = sha
        print("deployed rows:", len(rows), "files:", len(os.listdir("blobs")))
        keep = sorted(rows, key=lambda p: int(p.split("/")[1]))[-2:]
        rows = {p: s for p, s in rows.items() if p in keep}
        print("retention keeps:", ", ".join(sorted(rows)))
        print("after retention rows:", len(rows), "files:", len(os.listdir("blobs")))
        used = set(rows.values())
        for f in os.listdir("blobs"):
            if f not in used:
                os.remove(f"blobs/{f}")
        print("after garbage collection rows:", len(rows), "files:", len(os.listdir("blobs")))
        X
        python3 demo.py
    output:
        deployed rows: 5 files: 5
        retention keeps: accounts-api/4, accounts-api/5
        after retention rows: 2 files: 5
        after garbage collection rows: 2 files: 2

try_it_out 2: clean up
    command:
        rm -rf /tmp/p17-7; echo cleaned
    output:
        cleaned
NOTES

#8. write a permission table as json and check six requests against it.
# write the table and the checker
rm -rf /tmp/p17-8 && mkdir -p /tmp/p17-8 && cd /tmp/p17-8
cat > perms.json <<'X'
[{"name": "release", "groups": {"ci-deployers": ["read", "write"], "developers": ["read"]},
  "include": ["accounts-api/*"], "exclude": ["accounts-api/latest"]}]
X
cat > check.py <<'X'
import json
from fnmatch import fnmatch
targets = json.load(open("perms.json"))
def allowed(group, action, path):
    for t in targets:
        if action in t["groups"].get(group, []) and any(fnmatch(path, p) for p in t["include"]) and not any(fnmatch(path, p) for p in t["exclude"]):
            return True
    return False
for group, action, path in [("ci-deployers", "write", "accounts-api/44-1dcebe6"), ("ci-deployers", "write", "accounts-api/latest"),
                            ("developers", "read", "accounts-api/44-1dcebe6"), ("developers", "write", "accounts-api/44-1dcebe6"),
                            ("ci-deployers", "delete", "accounts-api/44-1dcebe6"), ("strangers", "read", "accounts-api/44-1dcebe6")]:
    print("allow" if allowed(group, action, path) else "deny ", group, action, path)
X
python3 check.py
# clean up
rm -rf /tmp/p17-8; echo cleaned
: <<'NOTES'
a permission target names groups, the actions each group has, and the paths it covers, with includes and excludes
a request is allowed when some target gives the user's group that action on a path that matches an include and no exclude
ci-deployers may write release paths but not the latest tag, developers may only read, and nobody has delete
a request that matches no row is denied, the default is no
the table is a small model of the permission targets in the real product, the real json fields have other names

try_it_out 1: write the table and the checker
    command:
        rm -rf /tmp/p17-8 && mkdir -p /tmp/p17-8 && cd /tmp/p17-8
        cat > perms.json <<'X'
        [{"name": "release", "groups": {"ci-deployers": ["read", "write"], "developers": ["read"]},
          "include": ["accounts-api/*"], "exclude": ["accounts-api/latest"]}]
        X
        cat > check.py <<'X'
        import json
        from fnmatch import fnmatch
        targets = json.load(open("perms.json"))
        def allowed(group, action, path):
            for t in targets:
                if action in t["groups"].get(group, []) and any(fnmatch(path, p) for p in t["include"]) and not any(fnmatch(path, p) for p in t["exclude"]):
                    return True
            return False
        for group, action, path in [("ci-deployers", "write", "accounts-api/44-1dcebe6"), ("ci-deployers", "write", "accounts-api/latest"),
                                    ("developers", "read", "accounts-api/44-1dcebe6"), ("developers", "write", "accounts-api/44-1dcebe6"),
                                    ("ci-deployers", "delete", "accounts-api/44-1dcebe6"), ("strangers", "read", "accounts-api/44-1dcebe6")]:
            print("allow" if allowed(group, action, path) else "deny ", group, action, path)
        X
        python3 check.py
    output:
        allow ci-deployers write accounts-api/44-1dcebe6
        deny  ci-deployers write accounts-api/latest
        allow developers read accounts-api/44-1dcebe6
        deny  developers write accounts-api/44-1dcebe6
        deny  ci-deployers delete accounts-api/44-1dcebe6
        deny  strangers read accounts-api/44-1dcebe6

try_it_out 2: clean up
    command:
        rm -rf /tmp/p17-8; echo cleaned
    output:
        cleaned
NOTES
