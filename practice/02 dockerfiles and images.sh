# 02 dockerfiles and images: solved practice questions
# every question is small and runs on its own, with only docker and a shell
# run the whole file with: bash "02 dockerfiles and images.sh"   (or copy one question at a time)
# it needs a bash shell: linux, macos, wsl or git bash on windows, with docker running
# the base image here is pybase:2, a stand-in built on the machine used to write this doc, because docker hub was not reachable there
# on your own machine use python:3.13-slim wherever pybase:2 is written, the commands are the same
# the multi-line blocks that start with : ' are shell comments, the same job the triple-quote notes do in the python practice files
# apostrophes are avoided inside those blocks so that the quotes stay balanced
# each question builds its own small folder under /tmp, so this file stands alone
# the outputs were printed when each question was run for real, times and random port numbers will differ on your machine

#1. build a six-line dockerfile, read the build output step by step, and run the result.
# make the build folder
rm -rf /tmp/p1 && mkdir -p /tmp/p1 && cd /tmp/p1 && printf "print(\"hello from app.py\")\n" > app.py && printf "FROM pybase:2\nWORKDIR /code\nCOPY app.py .\nRUN echo building\nCMD [\"python3\", \"app.py\"]\n" > Dockerfile && cat Dockerfile
# build it and keep the step lines
cd /tmp/p1 && docker build --no-cache --progress=plain -t p1:1 . 2>&1 | grep -E "^#[0-9]+ \[[0-9]/[0-9]\]"
# run it
docker run --rm p1:1
# clean up
docker rmi p1:1 >/dev/null; rm -rf /tmp/p1; echo cleaned
: '
docker build reads the dockerfile top to bottom, one numbered step per instruction
--progress=plain prints the long form, grep keeps only the step lines
the cmd line is not a numbered step, it only records the default command
docker run starts a container from the new image and the cmd prints the message

try_it_out 1: make the build folder
    command:
        rm -rf /tmp/p1 && mkdir -p /tmp/p1 && cd /tmp/p1 && printf "print(\"hello from app.py\")\n" > app.py && printf "FROM pybase:2\nWORKDIR /code\nCOPY app.py .\nRUN echo building\nCMD [\"python3\", \"app.py\"]\n" > Dockerfile && cat Dockerfile
    output:
        FROM pybase:2
        WORKDIR /code
        COPY app.py .
        RUN echo building
        CMD ["python3", "app.py"]

try_it_out 2: build it and keep the step lines
    command:
        cd /tmp/p1 && docker build --no-cache --progress=plain -t p1:1 . 2>&1 | grep -E "^#[0-9]+ \[[0-9]/[0-9]\]"
    output:
        #4 [1/4] FROM docker.io/library/pybase:2@sha256:a72c4e4992155cad798217d62628a486c3e5ae1e3670ae19dbe414fe389b4d5e
        #5 [2/4] WORKDIR /code
        #7 [3/4] COPY app.py .
        #8 [4/4] RUN echo building

try_it_out 3: run it
    command:
        docker run --rm p1:1
    output:
        hello from app.py

try_it_out 4: clean up
    command:
        docker rmi p1:1 >/dev/null; rm -rf /tmp/p1; echo cleaned
    output:
        cleaned
'

#2. show the three results of echo $HOME in shell form, plain exec form, and exec form with a shell.
# make the build folder
rm -rf /tmp/p2 && mkdir -p /tmp/p2 && cd /tmp/p2 && printf "FROM pybase:2\nRUN echo \"shell form: home is \$HOME\"\nRUN [\"echo\", \"exec form: home is \$HOME\"]\nRUN [\"/bin/sh\", \"-c\", \"echo exec form with a shell: home is \$HOME\"]\n" > Dockerfile && cat Dockerfile
# build and keep the three lines
cd /tmp/p2 && docker build --no-cache --progress=plain . 2>&1 | grep "home is"
# clean up
rm -rf /tmp/p2; echo cleaned
: '
shell form runs through /bin/sh -c, so the shell replaces $HOME with a value
plain exec form starts the program with no shell, so $HOME stays as the text you typed
exec form with /bin/sh -c brings the shell back on purpose
grep keeps only the lines the three commands printed during the build

try_it_out 1: make the build folder
    command:
        rm -rf /tmp/p2 && mkdir -p /tmp/p2 && cd /tmp/p2 && printf "FROM pybase:2\nRUN echo \"shell form: home is \$HOME\"\nRUN [\"echo\", \"exec form: home is \$HOME\"]\nRUN [\"/bin/sh\", \"-c\", \"echo exec form with a shell: home is \$HOME\"]\n" > Dockerfile && cat Dockerfile
    output:
        FROM pybase:2
        RUN echo "shell form: home is $HOME"
        RUN ["echo", "exec form: home is $HOME"]
        RUN ["/bin/sh", "-c", "echo exec form with a shell: home is $HOME"]

try_it_out 2: build and keep the three lines
    command:
        cd /tmp/p2 && docker build --no-cache --progress=plain . 2>&1 | grep "home is"
    output:
        #5 [2/4] RUN echo "shell form: home is $HOME"
        #5 0.133 shell form: home is /root
        #6 [3/4] RUN ["echo", "exec form: home is $HOME"]
        #6 0.151 exec form: home is $HOME
        #7 [4/4] RUN ["/bin/sh", "-c", "echo exec form with a shell: home is $HOME"]
        #7 0.160 exec form with a shell: home is /root

try_it_out 3: clean up
    command:
        rm -rf /tmp/p2; echo cleaned
    output:
        cleaned
'

#3. prove that an arg is invisible to the running program while an env is visible, and that -e overrides an env.
# make the build folder
rm -rf /tmp/p3 && mkdir -p /tmp/p3 && cd /tmp/p3 && printf "FROM pybase:2\nARG VERSION=1.0\nENV APP_ENV=development\nENV APP_VERSION=\$VERSION\nCMD [\"env\"]\n" > Dockerfile && cat Dockerfile
# build with the default and with a new value
cd /tmp/p3 && docker build -q -t p3:1 . >/dev/null && docker build -q --build-arg VERSION=2.5 -t p3:2 . >/dev/null && echo built
# what the running program sees
docker run --rm p3:1 | grep -E "APP_|VERSION"; docker run --rm p3:2 | grep -E "APP_|VERSION"
# override an env at run time
docker run --rm -e APP_ENV=production p3:1 | grep APP_ENV
# the arg is in the history
docker history --no-trunc --format "{{.CreatedBy}}" p3:2 | grep "ARG VERSION"
# clean up
docker rmi p3:1 p3:2 >/dev/null; rm -rf /tmp/p3; echo cleaned
: '
arg exists only while building, --build-arg changes it for one build
env is stored in the image and every container sees it
grep for VERSION shows only APP_VERSION, there is no VERSION line, so the arg is not in the container
docker run -e changes an env for one container without rebuilding
docker history shows the arg line, so never put a secret in an arg

try_it_out 1: make the build folder
    command:
        rm -rf /tmp/p3 && mkdir -p /tmp/p3 && cd /tmp/p3 && printf "FROM pybase:2\nARG VERSION=1.0\nENV APP_ENV=development\nENV APP_VERSION=\$VERSION\nCMD [\"env\"]\n" > Dockerfile && cat Dockerfile
    output:
        FROM pybase:2
        ARG VERSION=1.0
        ENV APP_ENV=development
        ENV APP_VERSION=$VERSION
        CMD ["env"]

try_it_out 2: build with the default and with a new value
    command:
        cd /tmp/p3 && docker build -q -t p3:1 . >/dev/null && docker build -q --build-arg VERSION=2.5 -t p3:2 . >/dev/null && echo built
    output:
        built

try_it_out 3: what the running program sees
    command:
        docker run --rm p3:1 | grep -E "APP_|VERSION"; docker run --rm p3:2 | grep -E "APP_|VERSION"
    output:
        APP_ENV=development
        APP_VERSION=1.0
        APP_ENV=development
        APP_VERSION=2.5

try_it_out 4: override an env at run time
    command:
        docker run --rm -e APP_ENV=production p3:1 | grep APP_ENV
    output:
        APP_ENV=production

try_it_out 5: the arg is in the history
    command:
        docker history --no-trunc --format "{{.CreatedBy}}" p3:2 | grep "ARG VERSION"
    output:
        ARG VERSION=2.5

try_it_out 6: clean up
    command:
        docker rmi p3:1 p3:2 >/dev/null; rm -rf /tmp/p3; echo cleaned
    output:
        cleaned
'

#4. show that expose alone leaves a port unreachable, and that -P makes it reachable.
# make the build folder
rm -rf /tmp/p4 && mkdir -p /tmp/p4 && cd /tmp/p4 && printf "FROM pybase:2\nEXPOSE 8000\nCMD [\"python3\", \"-m\", \"http.server\", \"8000\"]\n" > Dockerfile && docker build -q -t p4:1 . >/dev/null && echo built
# start one container without publishing
docker run -d --name p4a p4:1 >/dev/null; docker ps --filter name=p4a --format "table {{.Names}}\t{{.Ports}}"
# start one with -P and call it
docker run -d --name p4b -P p4:1 >/dev/null; sleep 2; P=$(docker port p4b 8000/tcp | head -1 | cut -d: -f2); echo "host port: $P"; curl -s -o /dev/null -w "%{http_code}\n" http://127.0.0.1:$P/
# clean up
docker rm -f p4a p4b >/dev/null; docker rmi p4:1 >/dev/null; rm -rf /tmp/p4; echo cleaned
: '
expose records a port in the image, it opens nothing
without -p or -P the docker ps ports column shows 8000/tcp with no arrow
-P publishes every exposed port on a random free host port
docker port prints the host side, curl answers 200 when it works
the random port number will be different on your machine

try_it_out 1: make the build folder
    command:
        rm -rf /tmp/p4 && mkdir -p /tmp/p4 && cd /tmp/p4 && printf "FROM pybase:2\nEXPOSE 8000\nCMD [\"python3\", \"-m\", \"http.server\", \"8000\"]\n" > Dockerfile && docker build -q -t p4:1 . >/dev/null && echo built
    output:
        built

try_it_out 2: start one container without publishing
    command:
        docker run -d --name p4a p4:1 >/dev/null; docker ps --filter name=p4a --format "table {{.Names}}\t{{.Ports}}"
    output:
        NAMES     PORTS
        p4a       8000/tcp

try_it_out 3: start one with -P and call it
    command:
        docker run -d --name p4b -P p4:1 >/dev/null; sleep 2; P=$(docker port p4b 8000/tcp | head -1 | cut -d: -f2); echo "host port: $P"; curl -s -o /dev/null -w "%{http_code}\n" http://127.0.0.1:$P/
    output:
        host port: 32773
        200

try_it_out 4: clean up
    command:
        docker rm -f p4a p4b >/dev/null; docker rmi p4:1 >/dev/null; rm -rf /tmp/p4; echo cleaned
    output:
        cleaned
'

#5. build three images and show how cmd and entrypoint combine.
# make three build folders
for n in cmd ep both; do rm -rf /tmp/p5$n; mkdir -p /tmp/p5$n; done; printf "FROM pybase:2\nCMD [\"echo\", \"from CMD\"]\n" > /tmp/p5cmd/Dockerfile; printf "FROM pybase:2\nENTRYPOINT [\"echo\", \"from ENTRYPOINT\"]\n" > /tmp/p5ep/Dockerfile; printf "FROM pybase:2\nENTRYPOINT [\"echo\", \"ENTRYPOINT says:\"]\nCMD [\"default argument\"]\n" > /tmp/p5both/Dockerfile; for n in cmd ep both; do docker build -q -t p5-$n:1 /tmp/p5$n >/dev/null; done; echo built
# only cmd
docker run --rm p5-cmd:1; docker run --rm p5-cmd:1 echo replaced
# only entrypoint
docker run --rm p5-ep:1; docker run --rm p5-ep:1 extra words
# both
docker run --rm p5-both:1; docker run --rm p5-both:1 my own argument; docker run --rm --entrypoint echo p5-both:1 replaced the entrypoint
# clean up
docker rmi p5-cmd:1 p5-ep:1 p5-both:1 >/dev/null; rm -rf /tmp/p5cmd /tmp/p5ep /tmp/p5both; echo cleaned
: '
only cmd: words typed after the image name replace it
only entrypoint: words typed after the image name are added after it
both: cmd is the default argument of the entrypoint, typed words replace cmd only
--entrypoint is the only way to replace the entrypoint

try_it_out 1: make three build folders
    command:
        for n in cmd ep both; do rm -rf /tmp/p5$n; mkdir -p /tmp/p5$n; done; printf "FROM pybase:2\nCMD [\"echo\", \"from CMD\"]\n" > /tmp/p5cmd/Dockerfile; printf "FROM pybase:2\nENTRYPOINT [\"echo\", \"from ENTRYPOINT\"]\n" > /tmp/p5ep/Dockerfile; printf "FROM pybase:2\nENTRYPOINT [\"echo\", \"ENTRYPOINT says:\"]\nCMD [\"default argument\"]\n" > /tmp/p5both/Dockerfile; for n in cmd ep both; do docker build -q -t p5-$n:1 /tmp/p5$n >/dev/null; done; echo built
    output:
        built

try_it_out 2: only cmd
    command:
        docker run --rm p5-cmd:1; docker run --rm p5-cmd:1 echo replaced
    output:
        from CMD
        replaced

try_it_out 3: only entrypoint
    command:
        docker run --rm p5-ep:1; docker run --rm p5-ep:1 extra words
    output:
        from ENTRYPOINT
        from ENTRYPOINT extra words

try_it_out 4: both
    command:
        docker run --rm p5-both:1; docker run --rm p5-both:1 my own argument; docker run --rm --entrypoint echo p5-both:1 replaced the entrypoint
    output:
        ENTRYPOINT says: default argument
        ENTRYPOINT says: my own argument
        replaced the entrypoint

try_it_out 5: clean up
    command:
        docker rmi p5-cmd:1 p5-ep:1 p5-both:1 >/dev/null; rm -rf /tmp/p5cmd /tmp/p5ep /tmp/p5both; echo cleaned
    output:
        cleaned
'

#6. measure the build cache: first build, rebuild, after a code change, and with the lines in the bad order.
# make the build folder and the helper script
rm -rf /tmp/p6 && mkdir -p /tmp/p6 && cd /tmp/p6 && echo "# packages $(date +%s%N)" > requirements.txt && echo "print(1) # $(date +%s%N)" > app.py && printf "FROM pybase:2\nWORKDIR /code\nCOPY requirements.txt .\nRUN python3 -c \"import time; time.sleep(3)\"\nCOPY app.py .\nCMD [\"python3\", \"app.py\"]\n" > Dockerfile && printf "FROM pybase:2\nWORKDIR /code\nCOPY . .\nRUN python3 -c \"import time; time.sleep(3)\"\nCMD [\"python3\", \"app.py\"]\n" > Dockerfile.bad && printf "s=\$(date +%%s)\nout=\$(docker build --progress=plain \"\$@\" . 2>&1)\ne=\$(date +%%s)\nid=\$(echo \"\$out\" | awk '/RUN python3/{print substr(\$1,2); exit}')\nif echo \"\$out\" | grep -q \"^#\$id CACHED\"; then echo \"slow step: CACHED\"; else echo \"slow step: ran\"; fi\necho \"took \$((e - s)) seconds\"\n" > b.sh && ls
# first build, nothing cached
cd /tmp/p6 && bash b.sh --no-cache -t p6:1
# second build, nothing changed
cd /tmp/p6 && bash b.sh -t p6:1
# after changing app.py, good order
cd /tmp/p6 && echo "# edit $(date +%s%N)" >> app.py && bash b.sh -t p6:1
# bad order: build once, change app.py, build again
cd /tmp/p6 && bash b.sh -f Dockerfile.bad -t p6:2 | head -1; echo "# edit $(date +%s%N)" >> app.py && bash b.sh -f Dockerfile.bad -t p6:2
# clean up
docker rmi p6:1 p6:2 >/dev/null; rm -rf /tmp/p6; echo cleaned
: '
the slow step stands in for pip install, it just waits 3 seconds
good order copies the package list and runs the slow step before the code
the little script b.sh builds and prints whether the slow step was CACHED or ran, and the seconds it took
a rebuild with nothing changed reuses the slow step
after a code change the slow step is still reused in the good order, only the last copy runs again
in the bad order the code is copied first, so the code change makes the slow step run again
the files get a unique stamp so an earlier run of this file cannot leave a matching cache entry behind
seconds are whole seconds from date, so a fast build can print 0

try_it_out 1: make the build folder and the helper script
    command:
        rm -rf /tmp/p6 && mkdir -p /tmp/p6 && cd /tmp/p6 && echo "# packages $(date +%s%N)" > requirements.txt && echo "print(1) # $(date +%s%N)" > app.py && printf "FROM pybase:2\nWORKDIR /code\nCOPY requirements.txt .\nRUN python3 -c \"import time; time.sleep(3)\"\nCOPY app.py .\nCMD [\"python3\", \"app.py\"]\n" > Dockerfile && printf "FROM pybase:2\nWORKDIR /code\nCOPY . .\nRUN python3 -c \"import time; time.sleep(3)\"\nCMD [\"python3\", \"app.py\"]\n" > Dockerfile.bad && printf "s=\$(date +%%s)\nout=\$(docker build --progress=plain \"\$@\" . 2>&1)\ne=\$(date +%%s)\nid=\$(echo \"\$out\" | awk '/RUN python3/{print substr(\$1,2); exit}')\nif echo \"\$out\" | grep -q \"^#\$id CACHED\"; then echo \"slow step: CACHED\"; else echo \"slow step: ran\"; fi\necho \"took \$((e - s)) seconds\"\n" > b.sh && ls
    output:
        Dockerfile
        Dockerfile.bad
        app.py
        b.sh
        requirements.txt

try_it_out 2: first build, nothing cached
    command:
        cd /tmp/p6 && bash b.sh --no-cache -t p6:1
    output:
        slow step: ran
        took 3 seconds

try_it_out 3: second build, nothing changed
    command:
        cd /tmp/p6 && bash b.sh -t p6:1
    output:
        slow step: CACHED
        took 0 seconds

try_it_out 4: after changing app.py, good order
    command:
        cd /tmp/p6 && echo "# edit $(date +%s%N)" >> app.py && bash b.sh -t p6:1
    output:
        slow step: CACHED
        took 1 seconds

try_it_out 5: bad order: build once, change app.py, build again
    command:
        cd /tmp/p6 && bash b.sh -f Dockerfile.bad -t p6:2 | head -1; echo "# edit $(date +%s%N)" >> app.py && bash b.sh -f Dockerfile.bad -t p6:2
    output:
        slow step: ran
        slow step: ran
        took 4 seconds

try_it_out 6: clean up
    command:
        docker rmi p6:1 p6:2 >/dev/null; rm -rf /tmp/p6; echo cleaned
    output:
        cleaned
'

#7. show what a .dockerignore keeps out of an image.
# make the build folder
rm -rf /tmp/p7 && mkdir -p /tmp/p7 && cd /tmp/p7 && echo "print(1)" > app.py && echo "SECRET_KEY=made-up-test-value" > .env && head -c 5000000 /dev/zero > big.log && printf "FROM pybase:2\nWORKDIR /code\nCOPY . .\n" > Dockerfile && ls -a
# without .dockerignore
cd /tmp/p7 && docker build --no-cache --progress=plain -t p7:1 . 2>&1 | grep "transferring context" | tail -1; docker run --rm p7:1 ls -a /code
# add the ignore file and build again
cd /tmp/p7 && printf ".env\n*.log\nDockerfile\n.dockerignore\n" > .dockerignore && docker build --no-cache --progress=plain -t p7:2 . 2>&1 | grep "transferring context" | tail -1; docker run --rm p7:2 ls -a /code
# clean up
docker rmi p7:1 p7:2 >/dev/null; rm -rf /tmp/p7; echo cleaned
: '
COPY . . copies everything in the build folder, secrets included
the file .dockerignore lists paths that are not sent to the build at all
ls -a inside the image shows what really arrived
the .env values here are made up for the test

try_it_out 1: make the build folder
    command:
        rm -rf /tmp/p7 && mkdir -p /tmp/p7 && cd /tmp/p7 && echo "print(1)" > app.py && echo "SECRET_KEY=made-up-test-value" > .env && head -c 5000000 /dev/zero > big.log && printf "FROM pybase:2\nWORKDIR /code\nCOPY . .\n" > Dockerfile && ls -a
    output:
        .
        ..
        .env
        Dockerfile
        app.py
        big.log

try_it_out 2: without .dockerignore
    command:
        cd /tmp/p7 && docker build --no-cache --progress=plain -t p7:1 . 2>&1 | grep "transferring context" | tail -1; docker run --rm p7:1 ls -a /code
    output:
        #6 transferring context: 5.00MB 0.0s done
        .
        ..
        .env
        Dockerfile
        app.py
        big.log

try_it_out 3: add the ignore file and build again
    command:
        cd /tmp/p7 && printf ".env\n*.log\nDockerfile\n.dockerignore\n" > .dockerignore && docker build --no-cache --progress=plain -t p7:2 . 2>&1 | grep "transferring context" | tail -1; docker run --rm p7:2 ls -a /code
    output:
        #4 transferring context: 27B done
        .
        ..
        app.py

try_it_out 4: clean up
    command:
        docker rmi p7:1 p7:2 >/dev/null; rm -rf /tmp/p7; echo cleaned
    output:
        cleaned
'

#8. build a multi-stage image and prove a file from the first stage is not in the final one.
# make the build folder
rm -rf /tmp/p8 && mkdir -p /tmp/p8 && cd /tmp/p8 && printf "FROM pybase:2 AS builder\nWORKDIR /build\nRUN python3 -c \"import pathlib; pathlib.Path('big.bin').write_bytes(bytes(5000000)); pathlib.Path('result.txt').write_text('the finished product')\"\n\nFROM pybase:2\nWORKDIR /app\nCOPY --from=builder /build/result.txt .\nCMD [\"python3\", \"-c\", \"print(open('result.txt').read())\"]\n" > Dockerfile && cat Dockerfile
# build the final image and the builder stage alone
cd /tmp/p8 && docker build -q -t p8-final:1 . >/dev/null && docker build -q --target builder -t p8-builder:1 . >/dev/null && echo built
# the final image runs and has only the result
docker run --rm p8-final:1; docker run --rm p8-final:1 ls /app
# the builder stage has the big file, the final image does not
docker run --rm p8-builder:1 ls /build; docker run --rm p8-final:1 ls /build 2>&1 | head -1
# the sizes
docker images --format "table {{.Repository}}:{{.Tag}}\t{{.Size}}" | grep -E "REPOSITORY|p8-"
# clean up
docker rmi p8-final:1 p8-builder:1 >/dev/null; rm -rf /tmp/p8; echo cleaned
: '
the first stage makes a 5 mb file and a small result file
copy --from=builder carries only the result into the clean final stage
--target builder stops after the first stage so you can look inside it
ls of the build folder fails inside the final image, which proves the big file never travelled
docker images shows both sizes side by side

try_it_out 1: make the build folder
    command:
        rm -rf /tmp/p8 && mkdir -p /tmp/p8 && cd /tmp/p8 && printf "FROM pybase:2 AS builder\nWORKDIR /build\nRUN python3 -c \"import pathlib; pathlib.Path('big.bin').write_bytes(bytes(5000000)); pathlib.Path('result.txt').write_text('the finished product')\"\n\nFROM pybase:2\nWORKDIR /app\nCOPY --from=builder /build/result.txt .\nCMD [\"python3\", \"-c\", \"print(open('result.txt').read())\"]\n" > Dockerfile && cat Dockerfile
    output:
        FROM pybase:2 AS builder
        WORKDIR /build
        RUN python3 -c "import pathlib; pathlib.Path('big.bin').write_bytes(bytes(5000000)); pathlib.Path('result.txt').write_text('the finished product')"

        FROM pybase:2
        WORKDIR /app
        COPY --from=builder /build/result.txt .
        CMD ["python3", "-c", "print(open('result.txt').read())"]

try_it_out 2: build the final image and the builder stage alone
    command:
        cd /tmp/p8 && docker build -q -t p8-final:1 . >/dev/null && docker build -q --target builder -t p8-builder:1 . >/dev/null && echo built
    output:
        built

try_it_out 3: the final image runs and has only the result
    command:
        docker run --rm p8-final:1; docker run --rm p8-final:1 ls /app
    output:
        the finished product
        result.txt

try_it_out 4: the builder stage has the big file, the final image does not
    command:
        docker run --rm p8-builder:1 ls /build; docker run --rm p8-final:1 ls /build 2>&1 | head -1
    output:
        big.bin
        result.txt
        ls: cannot access '/build': No such file or directory

try_it_out 5: the sizes
    command:
        docker images --format "table {{.Repository}}:{{.Tag}}\t{{.Size}}" | grep -E "REPOSITORY|p8-"
    output:
        REPOSITORY:TAG          SIZE
        p8-builder:1            129MB
        p8-final:1              124MB

try_it_out 6: clean up
    command:
        docker rmi p8-final:1 p8-builder:1 >/dev/null; rm -rf /tmp/p8; echo cleaned
    output:
        cleaned
'
