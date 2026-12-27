# 04 docker compose: solved practice questions
# every question is small and runs on its own, with only docker (with the compose plugin) and a shell
# run the whole file with: bash "04 docker compose.sh"   (or copy one question at a time)
# it needs a bash shell: linux, macos, wsl or git bash on windows, with docker running
# the images here are stand-ins built on the machine used to write this doc, because docker hub was not reachable there
# on your own machine use python:3.13-slim wherever pybase:2 is written and postgres:16 wherever pgbase:1 is written
# the postgres stand-in has no pg_isready on its path, so the full path /usr/lib/postgresql/16/bin/pg_isready is used, with postgres:16 write just pg_isready
# pull_policy: never is only there because the stand-in images exist only locally, leave it out on your own machine
# the multi-line blocks that start with : ' are shell comments, the same job the triple-quote notes do in the python practice files
# apostrophes are avoided inside those blocks so that the quotes stay balanced
# each question builds its own small folder under /tmp, so this file stands alone
# the outputs were printed when each question was run for real, times, addresses and ids will differ on your machine

#1. write a compose file for a database alone, start it, look at it, and remove it.
# make the folder and the compose file
rm -rf /tmp/d04p/q1 && mkdir -p /tmp/d04p/q1 && cd /tmp/d04p/q1 && cat > compose.yaml <<'EOF'
services:
  db:
    image: pgbase:1
    pull_policy: never
    environment:
      POSTGRES_PASSWORD: testpw-not-real
    volumes:
      - dbdata:/var/lib/postgresql/data
volumes:
  dbdata:
EOF
cat compose.yaml
# see the file as compose reads it
cd /tmp/d04p/q1 && docker compose -p d04p-q1 config | grep -E 'name:|image:|source:'
# start it and list it
cd /tmp/d04p/q1 && docker compose -p d04p-q1 up -d 2>&1 | tail -3; docker compose -p d04p-q1 ps --format 'table {{.Service}}\t{{.Status}}'
# remove containers and network, the volume stays
cd /tmp/d04p/q1 && docker compose -p d04p-q1 down 2>&1 | tail -2; docker volume ls --filter name=^d04p-q1 --format '{{.Name}}'
# clean up
cd /tmp/d04p/q1 && docker compose -p d04p-q1 down -v >/dev/null 2>&1; rm -rf /tmp/d04p/q1; echo cleaned
: <<'NOTES'
services is the list of containers, db is the name of one service and also its host name on the network
config prints the file as compose understands it, with the project prefix on the names
up -d starts in the background, ps lists the containers of this project only
down stops and removes the containers and the network, the named volume is kept
a volume used by a service must also be declared in the top level volumes key

try_it_out 1: make the folder and the compose file
    command:
        rm -rf /tmp/d04p/q1 && mkdir -p /tmp/d04p/q1 && cd /tmp/d04p/q1 && cat > compose.yaml <<'EOF'
        services:
          db:
            image: pgbase:1
            pull_policy: never
            environment:
              POSTGRES_PASSWORD: testpw-not-real
            volumes:
              - dbdata:/var/lib/postgresql/data
        volumes:
          dbdata:
        EOF
        cat compose.yaml
    output:
        services:
          db:
            image: pgbase:1
            pull_policy: never
            environment:
              POSTGRES_PASSWORD: testpw-not-real
            volumes:
              - dbdata:/var/lib/postgresql/data
        volumes:
          dbdata:

try_it_out 2: see the file as compose reads it
    command:
        cd /tmp/d04p/q1 && docker compose -p d04p-q1 config | grep -E 'name:|image:|source:'
    output:
        name: d04p-q1
            image: pgbase:1
                source: dbdata
            name: d04p-q1_default
            name: d04p-q1_dbdata

try_it_out 3: start it and list it
    command:
        cd /tmp/d04p/q1 && docker compose -p d04p-q1 up -d 2>&1 | tail -3; docker compose -p d04p-q1 ps --format 'table {{.Service}}\t{{.Status}}'
    output:
         Container d04p-q1-db-1 Created 
         Container d04p-q1-db-1 Starting 
         Container d04p-q1-db-1 Started 
        SERVICE   STATUS
        db        Up Less than a second

try_it_out 4: remove containers and network, the volume stays
    command:
        cd /tmp/d04p/q1 && docker compose -p d04p-q1 down 2>&1 | tail -2; docker volume ls --filter name=^d04p-q1 --format '{{.Name}}'
    output:
         Network d04p-q1_default Removing 
         Network d04p-q1_default Removed 
        d04p-q1_dbdata

try_it_out 5: clean up
    command:
        cd /tmp/d04p/q1 && docker compose -p d04p-q1 down -v >/dev/null 2>&1; rm -rf /tmp/d04p/q1; echo cleaned
    output:
        cleaned
NOTES

#2. show that two services find each other by service name.
# make the compose file
rm -rf /tmp/d04p/q2 && mkdir -p /tmp/d04p/q2 && cd /tmp/d04p/q2 && cat > compose.yaml <<'EOF'
services:
  db:
    image: pgbase:1
    pull_policy: never
    environment:
      POSTGRES_PASSWORD: testpw-not-real
  client:
    image: pybase:2
    pull_policy: never
    command: ["python3", "-c", "import socket; print('db resolves to', socket.gethostbyname('db'))"]
    depends_on:
      - db
EOF
echo written
# run the client once and read its output
cd /tmp/d04p/q2 && docker compose -p d04p-q2 run --rm client 2>/dev/null
# the name is not a container name, it is the service name
cd /tmp/d04p/q2 && docker compose -p d04p-q2 ps --format '{{.Name}} {{.Service}}'
# clean up
cd /tmp/d04p/q2 && docker compose -p d04p-q2 down -v >/dev/null 2>&1; rm -rf /tmp/d04p/q2; echo cleaned
: <<'NOTES'
compose puts every service of the project on one network
the service name db becomes a host name, other containers resolve it with the embedded dns
the client prints the address db resolves to, the number will differ on your machine
no ports are published, the database is only reachable from inside the project
run starts only the services the client depends on, so without depends_on the name db would not resolve at all

try_it_out 1: make the compose file
    command:
        rm -rf /tmp/d04p/q2 && mkdir -p /tmp/d04p/q2 && cd /tmp/d04p/q2 && cat > compose.yaml <<'EOF'
        services:
          db:
            image: pgbase:1
            pull_policy: never
            environment:
              POSTGRES_PASSWORD: testpw-not-real
          client:
            image: pybase:2
            pull_policy: never
            command: ["python3", "-c", "import socket; print('db resolves to', socket.gethostbyname('db'))"]
            depends_on:
              - db
        EOF
        echo written
    output:
        written

try_it_out 2: run the client once and read its output
    command:
        cd /tmp/d04p/q2 && docker compose -p d04p-q2 run --rm client 2>/dev/null
    output:
        db resolves to 172.18.0.2

try_it_out 3: the name is not a container name, it is the service name
    command:
        cd /tmp/d04p/q2 && docker compose -p d04p-q2 ps --format '{{.Name}} {{.Service}}'
    output:
        d04p-q2-db-1 db

try_it_out 4: clean up
    command:
        cd /tmp/d04p/q2 && docker compose -p d04p-q2 down -v >/dev/null 2>&1; rm -rf /tmp/d04p/q2; echo cleaned
    output:
        cleaned
NOTES

#3. show that plain depends_on does not wait, and that a health condition does.
# make the two compose files
rm -rf /tmp/d04p/q3 && mkdir -p /tmp/d04p/q3 && cd /tmp/d04p/q3 && cat > plain.yaml <<'EOF'
services:
  server:
    image: pybase:2
    pull_policy: never
    command: ["sh", "-c", "sleep 4; exec python3 -m http.server 8000"]
  client:
    image: pybase:2
    pull_policy: never
    command: ["python3", "-c", "import socket; socket.create_connection(('server', 8000), timeout=2); print('connected')"]
    depends_on:
      - server
EOF
sed -e 's/^    depends_on:$/    depends_on:\n      server:\n        condition: service_healthy/' -e '/^      - server$/d' plain.yaml > healthy.yaml
python3 - <<'EOF2'
s = open('healthy.yaml').read()
hc = '''    healthcheck:
      test: ["CMD", "python3", "-c", "import socket; socket.create_connection(('127.0.0.1', 8000), timeout=1)"]
      interval: 1s
      retries: 20
'''
s = s.replace('  client:', hc + '  client:', 1)
open('healthy.yaml', 'w').write(s)
EOF2
cat healthy.yaml
# plain depends_on: the client is refused
cd /tmp/d04p/q3 && docker compose -p d04p-q3 -f plain.yaml up --abort-on-container-exit client 2>&1 | sed 's/\x1b\[[0-9;]*K//g' | grep -E 'ConnectionRefused|connected|exited with code' | sed 's/^ *//' | cut -c1-150; docker compose -p d04p-q3 -f plain.yaml down -v >/dev/null 2>&1
# health condition: the client waits and connects
cd /tmp/d04p/q3 && docker compose -p d04p-q3 -f healthy.yaml up --abort-on-container-exit client 2>&1 | sed 's/\x1b\[[0-9;]*K//g' | grep -E 'ConnectionRefused|connected|exited with code' | sed 's/^ *//' | cut -c1-150; docker compose -p d04p-q3 -f healthy.yaml down -v >/dev/null 2>&1
# clean up
rm -rf /tmp/d04p/q3; echo cleaned
: <<'NOTES'
the server service sleeps 4 seconds before it starts listening, like a database preparing its files
the client service tries to connect once and exits with the result
with the plain list form the client starts at once and is refused
with a healthcheck and condition service_healthy compose waits until the server answers
the health check is a python one-liner that tries to connect to the port

try_it_out 1: make the two compose files
    command:
        rm -rf /tmp/d04p/q3 && mkdir -p /tmp/d04p/q3 && cd /tmp/d04p/q3 && cat > plain.yaml <<'EOF'
        services:
          server:
            image: pybase:2
            pull_policy: never
            command: ["sh", "-c", "sleep 4; exec python3 -m http.server 8000"]
          client:
            image: pybase:2
            pull_policy: never
            command: ["python3", "-c", "import socket; socket.create_connection(('server', 8000), timeout=2); print('connected')"]
            depends_on:
              - server
        EOF
        sed -e 's/^    depends_on:$/    depends_on:\n      server:\n        condition: service_healthy/' -e '/^      - server$/d' plain.yaml > healthy.yaml
        python3 - <<'EOF2'
        s = open('healthy.yaml').read()
        hc = '''    healthcheck:
              test: ["CMD", "python3", "-c", "import socket; socket.create_connection(('127.0.0.1', 8000), timeout=1)"]
              interval: 1s
              retries: 20
        '''
        s = s.replace('  client:', hc + '  client:', 1)
        open('healthy.yaml', 'w').write(s)
        EOF2
        cat healthy.yaml
    output:
        services:
          server:
            image: pybase:2
            pull_policy: never
            command: ["sh", "-c", "sleep 4; exec python3 -m http.server 8000"]
            healthcheck:
              test: ["CMD", "python3", "-c", "import socket; socket.create_connection(('127.0.0.1', 8000), timeout=1)"]
              interval: 1s
              retries: 20
          client:
            image: pybase:2
            pull_policy: never
            command: ["python3", "-c", "import socket; socket.create_connection(('server', 8000), timeout=2); print('connected')"]
            depends_on:
              server:
                condition: service_healthy

try_it_out 2: plain depends_on: the client is refused
    command:
        cd /tmp/d04p/q3 && docker compose -p d04p-q3 -f plain.yaml up --abort-on-container-exit client 2>&1 | sed 's/\x1b\[[0-9;]*K//g' | grep -E 'ConnectionRefused|connected|exited with code' | sed 's/^ *//' | cut -c1-150; docker compose -p d04p-q3 -f plain.yaml down -v >/dev/null 2>&1
    output:
        client-1  |     import socket; socket.create_connection(('server', 8000), timeout=2); print('connected')
        client-1  | ConnectionRefusedError: [Errno 111] Connection refused

        client-1 exited with code 1

try_it_out 3: health condition: the client waits and connects
    command:
        cd /tmp/d04p/q3 && docker compose -p d04p-q3 -f healthy.yaml up --abort-on-container-exit client 2>&1 | sed 's/\x1b\[[0-9;]*K//g' | grep -E 'ConnectionRefused|connected|exited with code' | sed 's/^ *//' | cut -c1-150; docker compose -p d04p-q3 -f healthy.yaml down -v >/dev/null 2>&1
    output:
        client-1  | connected

        client-1 exited with code 0

try_it_out 4: clean up
    command:
        rm -rf /tmp/d04p/q3; echo cleaned
    output:
        cleaned
NOTES

#4. prove which value wins: dot env, the shell, environment, env_file and the run flag.
# make the folder
rm -rf /tmp/d04p/q4 && mkdir -p /tmp/d04p/q4 && cd /tmp/d04p/q4 && cat > compose.yaml <<'EOF'
services:
  show:
    image: pybase:2
    pull_policy: never
    command: ["sh", "-c", "env | grep -E '^(COLOR|SIZE|MODE|DOTENV)'"]
    env_file: [one.env, two.env]
    environment:
      COLOR: from-environment
      MODE: ${MODE:-from-default}
EOF
printf 'COLOR=from-one.env\nSIZE=from-one.env\n' > one.env
printf 'SIZE=from-two.env\n' > two.env
printf 'MODE=from-dot-env\nDOTENV_ONLY=never-reaches-the-container\n' > .env
ls -a
# the plain run
cd /tmp/d04p/q4 && docker compose -p d04p-q4 run --rm show 2>/dev/null
# a variable in the shell beats .env
cd /tmp/d04p/q4 && MODE=from-the-shell docker compose -p d04p-q4 run --rm show 2>/dev/null | grep MODE
# run -e beats environment
cd /tmp/d04p/q4 && docker compose -p d04p-q4 run --rm -e COLOR=from-run-flag show 2>/dev/null | grep COLOR
# without .env the default after :- is used
cd /tmp/d04p/q4 && mv .env .env.off; docker compose -p d04p-q4 run --rm show 2>/dev/null | grep MODE; mv .env.off .env
# clean up
cd /tmp/d04p/q4 && docker compose -p d04p-q4 down -v >/dev/null 2>&1; rm -rf /tmp/d04p/q4; echo cleaned
: <<'NOTES'
the file named .env only fills the dollar-brace blanks of compose.yaml, it is not given to the container
environment beats env_file, and a later env_file beats an earlier one
a variable in the shell beats the .env file, and run -e beats everything
the made-up values name the place they come from so the winner is obvious

try_it_out 1: make the folder
    command:
        rm -rf /tmp/d04p/q4 && mkdir -p /tmp/d04p/q4 && cd /tmp/d04p/q4 && cat > compose.yaml <<'EOF'
        services:
          show:
            image: pybase:2
            pull_policy: never
            command: ["sh", "-c", "env | grep -E '^(COLOR|SIZE|MODE|DOTENV)'"]
            env_file: [one.env, two.env]
            environment:
              COLOR: from-environment
              MODE: ${MODE:-from-default}
        EOF
        printf 'COLOR=from-one.env\nSIZE=from-one.env\n' > one.env
        printf 'SIZE=from-two.env\n' > two.env
        printf 'MODE=from-dot-env\nDOTENV_ONLY=never-reaches-the-container\n' > .env
        ls -a
    output:
        .
        ..
        .env
        compose.yaml
        one.env
        two.env

try_it_out 2: the plain run
    command:
        cd /tmp/d04p/q4 && docker compose -p d04p-q4 run --rm show 2>/dev/null
    output:
        MODE=from-dot-env
        SIZE=from-two.env
        COLOR=from-environment

try_it_out 3: a variable in the shell beats .env
    command:
        cd /tmp/d04p/q4 && MODE=from-the-shell docker compose -p d04p-q4 run --rm show 2>/dev/null | grep MODE
    output:
        MODE=from-the-shell

try_it_out 4: run -e beats environment
    command:
        cd /tmp/d04p/q4 && docker compose -p d04p-q4 run --rm -e COLOR=from-run-flag show 2>/dev/null | grep COLOR
    output:
        COLOR=from-run-flag

try_it_out 5: without .env the default after :- is used
    command:
        cd /tmp/d04p/q4 && mv .env .env.off; docker compose -p d04p-q4 run --rm show 2>/dev/null | grep MODE; mv .env.off .env
    output:
        MODE=from-default

try_it_out 6: clean up
    command:
        cd /tmp/d04p/q4 && docker compose -p d04p-q4 down -v >/dev/null 2>&1; rm -rf /tmp/d04p/q4; echo cleaned
    output:
        cleaned
NOTES

#5. show that data survives down and is deleted by down -v.
# make the compose file
rm -rf /tmp/d04p/q5 && mkdir -p /tmp/d04p/q5 && cd /tmp/d04p/q5 && cat > compose.yaml <<'EOF'
services:
  keeper:
    image: pybase:2
    pull_policy: never
    command: ["python3", "-c", "import os; p='/data/note.txt'; print('found:', open(p).read()) if os.path.exists(p) else (open(p,'w').write('written on the first run'), print('first run, file written'))"]
    volumes:
      - notes:/data
volumes:
  notes:
EOF
echo written
# first run
cd /tmp/d04p/q5 && docker compose -p d04p-q5 run --rm keeper 2>/dev/null
# down keeps the volume
cd /tmp/d04p/q5 && docker compose -p d04p-q5 down >/dev/null 2>&1; docker volume ls --filter name=^d04p-q5 --format '{{.Name}}'
# second run finds the file
cd /tmp/d04p/q5 && docker compose -p d04p-q5 run --rm keeper 2>/dev/null
# down -v removes the volume
cd /tmp/d04p/q5 && docker compose -p d04p-q5 down -v >/dev/null 2>&1; docker volume ls --filter name=^d04p-q5 --format '{{.Name}}'; echo '(nothing listed above means it is gone)'
# third run starts from nothing
cd /tmp/d04p/q5 && docker compose -p d04p-q5 run --rm keeper 2>/dev/null; docker compose -p d04p-q5 down -v >/dev/null 2>&1; rm -rf /tmp/d04p/q5
: <<'NOTES'
the service writes a file into a named volume the first time it runs and prints what it finds
down removes containers and the network but keeps the volume, so the second run finds the file
down -v also removes the volume, so the third run starts from nothing again
docker volume ls shows the volume with the project name as a prefix

try_it_out 1: make the compose file
    command:
        rm -rf /tmp/d04p/q5 && mkdir -p /tmp/d04p/q5 && cd /tmp/d04p/q5 && cat > compose.yaml <<'EOF'
        services:
          keeper:
            image: pybase:2
            pull_policy: never
            command: ["python3", "-c", "import os; p='/data/note.txt'; print('found:', open(p).read()) if os.path.exists(p) else (open(p,'w').write('written on the first run'), print('first run, file written'))"]
            volumes:
              - notes:/data
        volumes:
          notes:
        EOF
        echo written
    output:
        written

try_it_out 2: first run
    command:
        cd /tmp/d04p/q5 && docker compose -p d04p-q5 run --rm keeper 2>/dev/null
    output:
        first run, file written

try_it_out 3: down keeps the volume
    command:
        cd /tmp/d04p/q5 && docker compose -p d04p-q5 down >/dev/null 2>&1; docker volume ls --filter name=^d04p-q5 --format '{{.Name}}'
    output:
        d04p-q5_notes

try_it_out 4: second run finds the file
    command:
        cd /tmp/d04p/q5 && docker compose -p d04p-q5 run --rm keeper 2>/dev/null
    output:
        found: written on the first run

try_it_out 5: down -v removes the volume
    command:
        cd /tmp/d04p/q5 && docker compose -p d04p-q5 down -v >/dev/null 2>&1; docker volume ls --filter name=^d04p-q5 --format '{{.Name}}'; echo '(nothing listed above means it is gone)'
    output:
        (nothing listed above means it is gone)

try_it_out 6: third run starts from nothing
    command:
        cd /tmp/d04p/q5 && docker compose -p d04p-q5 run --rm keeper 2>/dev/null; docker compose -p d04p-q5 down -v >/dev/null 2>&1; rm -rf /tmp/d04p/q5
    output:
        first run, file written
NOTES

#6. merge a base file and an override, and see the rules: replace, merge, add up.
# make the files
rm -rf /tmp/d04p/q6 && mkdir -p /tmp/d04p/q6 && cd /tmp/d04p/q6 && cat > compose.yaml <<'EOF'
services:
  web:
    image: pybase:2
    pull_policy: never
    command: ["echo", "from base"]
    environment:
      A: from-base
      B: from-base
    ports:
      - "127.0.0.1:20481:8000"
EOF
cat > compose.override.yaml <<'EOF'
services:
  web:
    command: ["echo", "from override"]
    environment:
      B: from-override
      C: from-override
    ports:
      - "127.0.0.1:20482:8000"
EOF
cat > replace.yaml <<'EOF'
services:
  web:
    ports: !override
      - "127.0.0.1:20483:8000"
EOF
ls
# base alone
cd /tmp/d04p/q6 && docker compose -f compose.yaml config | grep -E 'echo|from |from-|published'
# base plus override, read automatically
cd /tmp/d04p/q6 && docker compose config | grep -E 'echo|from |from-|published'
# with !override on the ports
cd /tmp/d04p/q6 && docker compose -f compose.yaml -f compose.override.yaml -f replace.yaml config | grep -E 'published'
# clean up
rm -rf /tmp/d04p/q6; echo cleaned
: <<'NOTES'
a single value in the second file replaces the first
a map such as environment is merged key by key
a list such as ports is added up
the tag !override replaces a list instead of adding to it
a file named compose.override.yaml is read automatically next to compose.yaml

try_it_out 1: make the files
    command:
        rm -rf /tmp/d04p/q6 && mkdir -p /tmp/d04p/q6 && cd /tmp/d04p/q6 && cat > compose.yaml <<'EOF'
        services:
          web:
            image: pybase:2
            pull_policy: never
            command: ["echo", "from base"]
            environment:
              A: from-base
              B: from-base
            ports:
              - "127.0.0.1:20481:8000"
        EOF
        cat > compose.override.yaml <<'EOF'
        services:
          web:
            command: ["echo", "from override"]
            environment:
              B: from-override
              C: from-override
            ports:
              - "127.0.0.1:20482:8000"
        EOF
        cat > replace.yaml <<'EOF'
        services:
          web:
            ports: !override
              - "127.0.0.1:20483:8000"
        EOF
        ls
    output:
        compose.override.yaml
        compose.yaml
        replace.yaml

try_it_out 2: base alone
    command:
        cd /tmp/d04p/q6 && docker compose -f compose.yaml config | grep -E 'echo|from |from-|published'
    output:
              - echo
              - from base
              A: from-base
              B: from-base
                published: "20481"

try_it_out 3: base plus override, read automatically
    command:
        cd /tmp/d04p/q6 && docker compose config | grep -E 'echo|from |from-|published'
    output:
              - echo
              - from override
              A: from-base
              B: from-override
              C: from-override
                published: "20481"
                published: "20482"

try_it_out 4: with !override on the ports
    command:
        cd /tmp/d04p/q6 && docker compose -f compose.yaml -f compose.override.yaml -f replace.yaml config | grep -E 'published'
    output:
                published: "20483"

try_it_out 5: clean up
    command:
        rm -rf /tmp/d04p/q6; echo cleaned
    output:
        cleaned
NOTES

#7. keep a service switched off with a profile and start it on request.
# make the compose file
rm -rf /tmp/d04p/q7 && mkdir -p /tmp/d04p/q7 && cd /tmp/d04p/q7 && cat > compose.yaml <<'EOF'
services:
  app:
    image: pybase:2
    pull_policy: never
    command: ["sh", "-c", "echo app is running; sleep 30"]
  debug:
    image: pybase:2
    pull_policy: never
    profiles: ["tools"]
    command: ["echo", "debug tool ran"]
EOF
echo written
# services without and with the profile
cd /tmp/d04p/q7 && docker compose config --services | tr '\n' ' '; echo; docker compose --profile tools config --services | tr '\n' ' '; echo; COMPOSE_PROFILES=tools docker compose config --services | tr '\n' ' '; echo
# a plain up creates only app
cd /tmp/d04p/q7 && docker compose -p d04p-q7 up -d 2>&1 | grep -c Started; docker compose -p d04p-q7 ps -a --format '{{.Service}}'
# run starts the profile service on request
cd /tmp/d04p/q7 && docker compose -p d04p-q7 run --rm debug 2>/dev/null
# clean up
cd /tmp/d04p/q7 && docker compose -p d04p-q7 down -v >/dev/null 2>&1; rm -rf /tmp/d04p/q7; echo cleaned
: <<'NOTES'
a service with profiles is ignored by a plain up
config --services lists the services that would start
--profile NAME adds that profile, COMPOSE_PROFILES does the same from the environment
run on a service starts it even though its profile is not active

try_it_out 1: make the compose file
    command:
        rm -rf /tmp/d04p/q7 && mkdir -p /tmp/d04p/q7 && cd /tmp/d04p/q7 && cat > compose.yaml <<'EOF'
        services:
          app:
            image: pybase:2
            pull_policy: never
            command: ["sh", "-c", "echo app is running; sleep 30"]
          debug:
            image: pybase:2
            pull_policy: never
            profiles: ["tools"]
            command: ["echo", "debug tool ran"]
        EOF
        echo written
    output:
        written

try_it_out 2: services without and with the profile
    command:
        cd /tmp/d04p/q7 && docker compose config --services | tr '\n' ' '; echo; docker compose --profile tools config --services | tr '\n' ' '; echo; COMPOSE_PROFILES=tools docker compose config --services | tr '\n' ' '; echo
    output:
        app 
        app debug 
        app debug 

try_it_out 3: a plain up creates only app
    command:
        cd /tmp/d04p/q7 && docker compose -p d04p-q7 up -d 2>&1 | grep -c Started; docker compose -p d04p-q7 ps -a --format '{{.Service}}'
    output:
        1
        app

try_it_out 4: run starts the profile service on request
    command:
        cd /tmp/d04p/q7 && docker compose -p d04p-q7 run --rm debug 2>/dev/null
    output:
        debug tool ran

try_it_out 5: clean up
    command:
        cd /tmp/d04p/q7 && docker compose -p d04p-q7 down -v >/dev/null 2>&1; rm -rf /tmp/d04p/q7; echo cleaned
    output:
        cleaned
NOTES

#8. compare a password in an environment variable with a compose secret, as docker inspect sees them.
# make the compose files
rm -rf /tmp/d04p/q8 && mkdir -p /tmp/d04p/q8 && cd /tmp/d04p/q8 && mkdir secrets && echo testpw-not-real > secrets/db_password.txt
cat > env.yaml <<'EOF'
services:
  svc:
    image: pybase:2
    pull_policy: never
    command: ["sleep", "60"]
    environment:
      DB_PASSWORD: testpw-not-real
EOF
cat > secret.yaml <<'EOF'
services:
  svc:
    image: pybase:2
    pull_policy: never
    command: ["sleep", "60"]
    secrets: [db_password]
secrets:
  db_password:
    file: ./secrets/db_password.txt
EOF
ls
# start both and inspect the environment
cd /tmp/d04p/q8 && docker compose -p d04p-q8e -f env.yaml up -d >/dev/null 2>&1; docker compose -p d04p-q8s -f secret.yaml up -d >/dev/null 2>&1; echo 'environment variant:'; docker inspect d04p-q8e-svc-1 --format '{{range .Config.Env}}{{println .}}{{end}}' | grep PASSWORD; echo 'secret variant:'; docker inspect d04p-q8s-svc-1 --format '{{range .Config.Env}}{{println .}}{{end}}' | grep -c PASSWORD
# the secret is a mount, and the program can read it
cd /tmp/d04p/q8 && docker inspect d04p-q8s-svc-1 --format '{{range .Mounts}}{{.Destination}}{{println}}{{end}}'; docker exec d04p-q8s-svc-1 cat /run/secrets/db_password
# clean up
cd /tmp/d04p/q8 && docker compose -p d04p-q8e -f env.yaml down -v >/dev/null 2>&1; docker compose -p d04p-q8s -f secret.yaml down -v >/dev/null 2>&1; rm -rf /tmp/d04p/q8; echo cleaned
: <<'NOTES'
an environment variable is part of the container description, so docker inspect prints it
a secret is a file on the host mounted at /run/secrets/NAME, inspect shows only the mount
the program inside can still read the file, a secret is not encrypted
the password here is made up

try_it_out 1: make the compose files
    command:
        rm -rf /tmp/d04p/q8 && mkdir -p /tmp/d04p/q8 && cd /tmp/d04p/q8 && mkdir secrets && echo testpw-not-real > secrets/db_password.txt
        cat > env.yaml <<'EOF'
        services:
          svc:
            image: pybase:2
            pull_policy: never
            command: ["sleep", "60"]
            environment:
              DB_PASSWORD: testpw-not-real
        EOF
        cat > secret.yaml <<'EOF'
        services:
          svc:
            image: pybase:2
            pull_policy: never
            command: ["sleep", "60"]
            secrets: [db_password]
        secrets:
          db_password:
            file: ./secrets/db_password.txt
        EOF
        ls
    output:
        env.yaml
        secret.yaml
        secrets

try_it_out 2: start both and inspect the environment
    command:
        cd /tmp/d04p/q8 && docker compose -p d04p-q8e -f env.yaml up -d >/dev/null 2>&1; docker compose -p d04p-q8s -f secret.yaml up -d >/dev/null 2>&1; echo 'environment variant:'; docker inspect d04p-q8e-svc-1 --format '{{range .Config.Env}}{{println .}}{{end}}' | grep PASSWORD; echo 'secret variant:'; docker inspect d04p-q8s-svc-1 --format '{{range .Config.Env}}{{println .}}{{end}}' | grep -c PASSWORD
    output:
        environment variant:
        DB_PASSWORD=testpw-not-real
        secret variant:
        0

try_it_out 3: the secret is a mount, and the program can read it
    command:
        cd /tmp/d04p/q8 && docker inspect d04p-q8s-svc-1 --format '{{range .Mounts}}{{.Destination}}{{println}}{{end}}'; docker exec d04p-q8s-svc-1 cat /run/secrets/db_password
    output:
        /run/secrets/db_password

        testpw-not-real

try_it_out 4: clean up
    command:
        cd /tmp/d04p/q8 && docker compose -p d04p-q8e -f env.yaml down -v >/dev/null 2>&1; docker compose -p d04p-q8s -f secret.yaml down -v >/dev/null 2>&1; rm -rf /tmp/d04p/q8; echo cleaned
    output:
        cleaned
NOTES
