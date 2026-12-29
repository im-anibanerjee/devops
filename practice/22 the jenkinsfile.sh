# 22 the jenkinsfile: solved practice questions
# every question is small and runs on its own, with bash, python3 and (questions 1 and 7) the checker of this course
# jenkins is not needed: the questions use real shell and python, and the checker jenkinsfile_lint.py, which is a stand-in for the declarative parser
# the checker lives in the folder jenkins/minirunner of the course; set MR to that folder when you run a question on its own
#   example: MR=/path/to/devops/jenkins/minirunner bash "22 the jenkinsfile.sh"
# when the whole file is run from the practice folder, MR is found by itself
# the multi-line blocks written as : <<'NOTES' are shell comments, the same job the triple-quote notes do in the python practice files
# each question builds its own small folder under /tmp, so this file stands alone
# the outputs were printed when each question was run for real, times will differ on your machine
MR="${MR:-$(cd "$(dirname "$0")/../jenkins/minirunner" 2>/dev/null && pwd)}"

#1. write a small declarative Jenkinsfile, check its shape with the checker, then remove the agent and read the error.
# write the file and check it
rm -rf /tmp/p15-1 && mkdir -p /tmp/p15-1 && cd /tmp/p15-1
cat > Jenkinsfile <<'X'
pipeline {
    agent any
    stages {
        stage('Test') {
            steps {
                sh 'python3 --version'
            }
        }
    }
}
X
python3 "$MR/jenkinsfile_lint.py" Jenkinsfile; echo "exit code: $?"
# remove the agent line and check again
cd /tmp/p15-1 && grep -v "agent any" Jenkinsfile > Jenkinsfile.noagent
python3 "$MR/jenkinsfile_lint.py" Jenkinsfile.noagent; echo "exit code: $?"
# put the sh straight into the stage and check again
cd /tmp/p15-1 && printf "pipeline {\n    agent any\n    stages {\n        stage('Test') {\n            sh 'python3 --version'\n        }\n    }\n}\n" > Jenkinsfile.nosteps
python3 "$MR/jenkinsfile_lint.py" Jenkinsfile.nosteps; echo "exit code: $?"
# clean up
rm -rf /tmp/p15-1; echo cleaned
: <<'NOTES'
a declarative file must have an agent and a stages block, and a stage must have exactly one body (steps, stages, parallel or matrix)
the checker reads the text only, it does not run groovy and it does not know which steps exist
the error line has the form file:line: ERROR: message, and the exit code is 1 when there is an error
jenkins itself would find the same kind of mistake before the first stage starts

try_it_out 1: write the file and check it
    command:
        rm -rf /tmp/p15-1 && mkdir -p /tmp/p15-1 && cd /tmp/p15-1
        cat > Jenkinsfile <<'X'
        pipeline {
            agent any
            stages {
                stage('Test') {
                    steps {
                        sh 'python3 --version'
                    }
                }
            }
        }
        X
        python3 "$MR/jenkinsfile_lint.py" Jenkinsfile; echo "exit code: $?"
    output:
        Jenkinsfile: ok (0 error(s), 0 warning(s), 1 stage(s))
        exit code: 0

try_it_out 2: remove the agent line and check again
    command:
        cd /tmp/p15-1 && grep -v "agent any" Jenkinsfile > Jenkinsfile.noagent
        python3 "$MR/jenkinsfile_lint.py" Jenkinsfile.noagent; echo "exit code: $?"
    output:
        Jenkinsfile.noagent:1: ERROR: pipeline has no agent (use agent any, or agent none and an agent in each stage)
        Jenkinsfile.noagent: FAILED (1 error(s), 0 warning(s), 1 stage(s))
        exit code: 1

try_it_out 3: put the sh straight into the stage and check again
    command:
        cd /tmp/p15-1 && printf "pipeline {\n    agent any\n    stages {\n        stage('Test') {\n            sh 'python3 --version'\n        }\n    }\n}\n" > Jenkinsfile.nosteps
        python3 "$MR/jenkinsfile_lint.py" Jenkinsfile.nosteps; echo "exit code: $?"
    output:
        Jenkinsfile.nosteps:4: ERROR: stage 'Test' needs exactly one of steps, stages, parallel or matrix (found 0)
        Jenkinsfile.nosteps:5: ERROR: 'sh' is not allowed inside a stage
        Jenkinsfile.nosteps: FAILED (2 error(s), 0 warning(s), 1 stage(s))
        exit code: 1

try_it_out 4: clean up
    command:
        rm -rf /tmp/p15-1; echo cleaned
    output:
        cleaned
NOTES

#2. show with the shell why a value with a semicolon inside a double-quoted string runs a second command, and how an environment variable avoids it.
# the double-quoted form: two commands run
risky='hello; echo INJECTED'
sh -xc "echo $risky"
# the safe form: one command, the text stays text
export RISKY='hello; echo INJECTED'
sh -xc 'echo "$RISKY"'
: <<'NOTES'
in a jenkinsfile, groovy expands a double-quoted string before the shell sees it; here the outer shell plays the part of groovy
this is a teaching analogy: the real thing happens inside jenkins, and the runner of the doc shows it with sh steps
the value is harmless text, but it contains a semicolon, so the command line becomes two commands
the safe form keeps the value in an environment variable and uses single quotes, so the inner shell reads it as one word
the same mechanism puts a secret into the command line if the secret is expanded in double quotes

try_it_out 1: the double-quoted form: two commands run
    command:
        risky='hello; echo INJECTED'
        sh -xc "echo $risky"
    output:
        + echo hello
        hello
        + echo INJECTED
        INJECTED

try_it_out 2: the safe form: one command, the text stays text
    command:
        export RISKY='hello; echo INJECTED'
        sh -xc 'echo "$RISKY"'
    output:
        + echo hello; echo INJECTED
        hello; echo INJECTED
NOTES

#3. make the three common failures by hand and read the exit codes 127, 1 and 126.
# a tool that is not installed
sh -xe -c 'terraform-not-installed version'; echo "exit code: $?"
# a general failure
sh -xe -c 'echo running tests; exit 1'; echo "exit code: $?"
# a file that is not executable
rm -rf /tmp/p15-3 && mkdir /tmp/p15-3 && cd /tmp/p15-3 && printf '#!/bin/sh\necho hi\n' > tool.sh && chmod 644 tool.sh
sh -xe -c './tool.sh'; echo "exit code: $?"
# clean up
rm -rf /tmp/p15-3; echo cleaned
: <<'NOTES'
jenkins prints ERROR: script returned exit code N when a sh step ends with a code other than 0
127 means command not found, 126 means found but not executable, 1 is a general failure
sh -xe prints each command with a plus sign and stops at the first failure: the same flags jenkins gives a sh step
read upward from the error line to the plus line that ran just before it

try_it_out 1: a tool that is not installed
    command:
        sh -xe -c 'terraform-not-installed version'; echo "exit code: $?"
    output:
        + terraform-not-installed version
        sh: 1: terraform-not-installed: not found
        exit code: 127

try_it_out 2: a general failure
    command:
        sh -xe -c 'echo running tests; exit 1'; echo "exit code: $?"
    output:
        + echo running tests
        running tests
        + exit 1
        exit code: 1

try_it_out 3: a file that is not executable
    command:
        rm -rf /tmp/p15-3 && mkdir /tmp/p15-3 && cd /tmp/p15-3 && printf '#!/bin/sh\necho hi\n' > tool.sh && chmod 644 tool.sh
        sh -xe -c './tool.sh'; echo "exit code: $?"
    output:
        + ./tool.sh
        sh: 1: ./tool.sh: Permission denied
        exit code: 126

try_it_out 4: clean up
    command:
        rm -rf /tmp/p15-3; echo cleaned
    output:
        cleaned
NOTES

#4. write a table in python that tells which post conditions fire for each pair of previous result and current result.
# print the table
python3 - <<'X'
ORDER = ["always", "changed", "fixed", "regression", "aborted", "failure", "success", "unstable", "unsuccessful", "cleanup"]
def fires(prev, cur):
    hit = {
        "always": True,
        "changed": prev is not None and prev != cur,
        "fixed": prev in ("FAILURE", "UNSTABLE") and cur == "SUCCESS",
        "regression": prev == "SUCCESS" and cur != "SUCCESS",
        "aborted": cur == "ABORTED",
        "failure": cur == "FAILURE",
        "success": cur == "SUCCESS",
        "unstable": cur == "UNSTABLE",
        "unsuccessful": cur != "SUCCESS",
        "cleanup": True,
    }
    return [c for c in ORDER if hit[c]]
for prev, cur in [("SUCCESS", "SUCCESS"), ("SUCCESS", "FAILURE"), ("FAILURE", "SUCCESS"), ("FAILURE", "FAILURE"), ("SUCCESS", "UNSTABLE"), ("SUCCESS", "ABORTED")]:
    print(f"{prev:8} -> {cur:8}: {', '.join(fires(prev, cur))}")
X
: <<'NOTES'
this is a teaching simulation of the table in the jenkins documentation, not jenkins code
always, failure, success, unstable and aborted look only at the current result
changed compares the current result with the previous one; fixed is a failure or unstable turning into success; regression is a success turning into something worse
unsuccessful fires for anything that is not success; cleanup always runs last
the order of the list is the order the documentation gives

try_it_out 1: print the table
    command:
        python3 - <<'X'
        ORDER = ["always", "changed", "fixed", "regression", "aborted", "failure", "success", "unstable", "unsuccessful", "cleanup"]
        def fires(prev, cur):
            hit = {
                "always": True,
                "changed": prev is not None and prev != cur,
                "fixed": prev in ("FAILURE", "UNSTABLE") and cur == "SUCCESS",
                "regression": prev == "SUCCESS" and cur != "SUCCESS",
                "aborted": cur == "ABORTED",
                "failure": cur == "FAILURE",
                "success": cur == "SUCCESS",
                "unstable": cur == "UNSTABLE",
                "unsuccessful": cur != "SUCCESS",
                "cleanup": True,
            }
            return [c for c in ORDER if hit[c]]
        for prev, cur in [("SUCCESS", "SUCCESS"), ("SUCCESS", "FAILURE"), ("FAILURE", "SUCCESS"), ("FAILURE", "FAILURE"), ("SUCCESS", "UNSTABLE"), ("SUCCESS", "ABORTED")]:
            print(f"{prev:8} -> {cur:8}: {', '.join(fires(prev, cur))}")
        X
    output:
        SUCCESS  -> SUCCESS : always, success, cleanup
        SUCCESS  -> FAILURE : always, changed, regression, failure, unsuccessful, cleanup
        FAILURE  -> SUCCESS : always, changed, fixed, success, cleanup
        FAILURE  -> FAILURE : always, failure, unsuccessful, cleanup
        SUCCESS  -> UNSTABLE: always, changed, regression, unstable, unsuccessful, cleanup
        SUCCESS  -> ABORTED : always, changed, regression, aborted, unsuccessful, cleanup
NOTES

#5. write the retry loop of a flaky command in shell and print each attempt.
# run the loop
rm -rf /tmp/p15-5 && mkdir /tmp/p15-5 && cd /tmp/p15-5
flaky() { n=$(cat count.txt 2>/dev/null || echo 0); echo $((n+1)) > count.txt; echo "attempt $((n+1))"; [ "$n" -ge 2 ]; }
for i in 1 2 3; do
  if flaky; then echo "succeeded on attempt $i"; break; fi
  [ "$i" -lt 3 ] && echo "Retrying" || echo "giving up"
done
# clean up
rm -rf /tmp/p15-5; echo cleaned
: <<'NOTES'
retry(3) in a jenkinsfile runs the inside again when it fails, up to three times
the command here fails twice and succeeds the third time, because it counts in a file
a build that is green after retries can hide failures: search the log for the word Retrying
the loop is a teaching version of the step, not the jenkins code

try_it_out 1: run the loop
    command:
        rm -rf /tmp/p15-5 && mkdir /tmp/p15-5 && cd /tmp/p15-5
        flaky() { n=$(cat count.txt 2>/dev/null || echo 0); echo $((n+1)) > count.txt; echo "attempt $((n+1))"; [ "$n" -ge 2 ]; }
        for i in 1 2 3; do
          if flaky; then echo "succeeded on attempt $i"; break; fi
          [ "$i" -lt 3 ] && echo "Retrying" || echo "giving up"
        done
    output:
        attempt 1
        Retrying
        attempt 2
        Retrying
        attempt 3
        succeeded on attempt 3

try_it_out 2: clean up
    command:
        rm -rf /tmp/p15-5; echo cleaned
    output:
        cleaned
NOTES

#6. mask a secret in a log by exact text, then show three forms of it that are not masked.
# mask by exact text
python3 - <<'X'
import base64
secret = "secret123"
lines = [
    "logging in with password " + secret,
    "reversed: " + secret[::-1],
    "first characters: " + secret[:4],
    "base64: " + base64.b64encode(secret.encode()).decode(),
]
for l in lines:
    print(l.replace(secret, "****"))
X
: <<'NOTES'
jenkins masks a secret by replacing its exact text with four stars in the console log
a reversed copy, the first few characters, and a base64 copy are different text, so they are not replaced
this is a teaching simulation of exact-text masking; the secret is made up
the lesson: never print a secret in any form, and do not rely on the mask as protection

try_it_out 1: mask by exact text
    command:
        python3 - <<'X'
        import base64
        secret = "secret123"
        lines = [
            "logging in with password " + secret,
            "reversed: " + secret[::-1],
            "first characters: " + secret[:4],
            "base64: " + base64.b64encode(secret.encode()).decode(),
        ]
        for l in lines:
            print(l.replace(secret, "****"))
        X
    output:
        logging in with password ****
        reversed: 321terces
        first characters: secr
        base64: c2VjcmV0MTIz
NOTES

#7. check a jenkinsfile whose post section has two blocks on one line, and fix it.
# check the bad file
rm -rf /tmp/p15-7 && mkdir /tmp/p15-7 && cd /tmp/p15-7
cat > Jenkinsfile.bad <<'X'
pipeline {
    agent any
    stages {
        stage('Build') {
            steps {
                echo 'building'
            }
        }
    }
    post {
        always { echo 'a' } failure { echo 'f' }
    }
}
X
python3 "$MR/jenkinsfile_lint.py" Jenkinsfile.bad; echo "exit code: $?"
# put each block on its own line and check again
cd /tmp/p15-7 && python3 - <<'X'
s = open("Jenkinsfile.bad").read().replace("        always { echo 'a' } failure { echo 'f' }\n", "        always { echo 'a' }\n        failure { echo 'f' }\n")
open("Jenkinsfile.good", "w").write(s)
X
python3 "$MR/jenkinsfile_lint.py" Jenkinsfile.good; echo "exit code: $?"
# clean up
rm -rf /tmp/p15-7; echo cleaned
: <<'NOTES'
in groovy a block followed by a second word on the same line is read as one expression: always({..}).failure({..})
the checker reports it in plain words; a real run can fail with an unhelpful error
the cure is one block per line
the file is checked as text only, nothing is run

try_it_out 1: check the bad file
    command:
        rm -rf /tmp/p15-7 && mkdir /tmp/p15-7 && cd /tmp/p15-7
        cat > Jenkinsfile.bad <<'X'
        pipeline {
            agent any
            stages {
                stage('Build') {
                    steps {
                        echo 'building'
                    }
                }
            }
            post {
                always { echo 'a' } failure { echo 'f' }
            }
        }
        X
        python3 "$MR/jenkinsfile_lint.py" Jenkinsfile.bad; echo "exit code: $?"
    output:
        Jenkinsfile.bad:11: ERROR: two blocks on one line after 'always': Groovy reads them as one expression, put each on its own line
        Jenkinsfile.bad: FAILED (1 error(s), 0 warning(s), 1 stage(s))
        exit code: 1

try_it_out 2: put each block on its own line and check again
    command:
        cd /tmp/p15-7 && python3 - <<'X'
        s = open("Jenkinsfile.bad").read().replace("        always { echo 'a' } failure { echo 'f' }\n", "        always { echo 'a' }\n        failure { echo 'f' }\n")
        open("Jenkinsfile.good", "w").write(s)
        X
        python3 "$MR/jenkinsfile_lint.py" Jenkinsfile.good; echo "exit code: $?"
    output:
        Jenkinsfile.good: ok (0 error(s), 0 warning(s), 1 stage(s))
        exit code: 0

try_it_out 3: clean up
    command:
        rm -rf /tmp/p15-7; echo cleaned
    output:
        cleaned
NOTES

#8. build the folder of a shared library, list the steps it defines, and read the name and version from an @Library line.
# make the library folder
rm -rf /tmp/p15-8 && mkdir -p /tmp/p15-8/lib/vars && cd /tmp/p15-8
cat > lib/vars/notifyTeam.groovy <<'X'
def call(String message) {
    echo "NOTIFY (sample step, nothing is sent): ${message}"
}
X
cat > lib/vars/accountsBuild.groovy <<'X'
def call(Map cfg = [:]) {
    echo "building ${cfg.name ?: 'accounts-api'}"
}
X
find lib -type f | sort
# list the steps the library defines
cd /tmp/p15-8 && for f in lib/vars/*.groovy; do echo "step: $(basename "$f" .groovy)"; done
# read the name and the version from an @Library line
cd /tmp/p15-8 && printf "@Library('accounts-lib@v1.0') _\n" > line.txt && python3 - <<'X'
import re
m = re.search(r"@Library\('([^@']+)(?:@([^']+))?'\)", open("line.txt").read())
print("library:", m.group(1))
print("version:", m.group(2) or "(default version)")
X
# clean up
rm -rf /tmp/p15-8; echo cleaned
: <<'NOTES'
each file in vars/ becomes a step with the name of the file; its call method runs when the step is used
src/ holds classes and resources/ holds other files, which this small library does not use
@Library('name@version') _ loads the library called name at the given version; the underscore stands for nothing to import
the library name and version here are made up, and no jenkins reads this folder: the listing is a teaching exercise

try_it_out 1: make the library folder
    command:
        rm -rf /tmp/p15-8 && mkdir -p /tmp/p15-8/lib/vars && cd /tmp/p15-8
        cat > lib/vars/notifyTeam.groovy <<'X'
        def call(String message) {
            echo "NOTIFY (sample step, nothing is sent): ${message}"
        }
        X
        cat > lib/vars/accountsBuild.groovy <<'X'
        def call(Map cfg = [:]) {
            echo "building ${cfg.name ?: 'accounts-api'}"
        }
        X
        find lib -type f | sort
    output:
        lib/vars/accountsBuild.groovy
        lib/vars/notifyTeam.groovy

try_it_out 2: list the steps the library defines
    command:
        cd /tmp/p15-8 && for f in lib/vars/*.groovy; do echo "step: $(basename "$f" .groovy)"; done
    output:
        step: accountsBuild
        step: notifyTeam

try_it_out 3: read the name and the version from an @Library line
    command:
        cd /tmp/p15-8 && printf "@Library('accounts-lib@v1.0') _\n" > line.txt && python3 - <<'X'
        import re
        m = re.search(r"@Library\('([^@']+)(?:@([^']+))?'\)", open("line.txt").read())
        print("library:", m.group(1))
        print("version:", m.group(2) or "(default version)")
        X
    output:
        library: accounts-lib
        version: v1.0

try_it_out 4: clean up
    command:
        rm -rf /tmp/p15-8; echo cleaned
    output:
        cleaned
NOTES
