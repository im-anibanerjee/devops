# 16 — A Jenkins pipeline for the FastAPI app, part 6 of 7: the helper files, in full

Everything up to here was the pipeline itself. This part shows the **scaffolding**: the files that exist only because this machine had no Jenkins, no GitHub and no cluster, each in full with a line-by-line explanation ([section 11](#11-the-helper-files-that-exist-only-for-this-machine-shown-in-full)). They are the stand-in runner that reads the Jenkinsfile, the stub `kubectl`, the script that builds the demo repository, the runner of doc 14 and its three stand-in steps, the Groovy checks and the two webhook demo scripts. They are not part of the Accounts API.

**Common questions about this part, and where each one is answered:**

- How does the stand-in runner read the Jenkinsfile, and what does it skip? → [section 11](#11-the-helper-files-that-exist-only-for-this-machine-shown-in-full)
- What does the stub `kubectl` accept, and why is it not Kubernetes? → [section 11](#11-the-helper-files-that-exist-only-for-this-machine-shown-in-full)
- How was the demo repository made, and can it be rebuilt? → [section 11](#11-the-helper-files-that-exist-only-for-this-machine-shown-in-full)
- How does the Groovy syntax check work, and what does it prove? → [section 11](#11-the-helper-files-that-exist-only-for-this-machine-shown-in-full)

---

## 11. The helper files that exist only for this machine, shown in full

### Simple version

Everything in this section is **scaffolding**: files that made it possible to run the pipeline's commands on a machine that has no Jenkins, no GitHub and no cluster. They are not part of the Accounts API and would not go into the application repository. They are shown in full, so that you can see exactly what stood in for what and what each stand-in does **not** do. Each one says so in its first lines.

### Real-life example

The scaffolding around a building under repair: planks, ropes and a temporary staircase. They are needed while the work is done, they are not part of the building, and an inspector wants to know exactly which parts of the photographed building were scaffolding.

### Real-world use case

Teams write small tools like these to try a pipeline on a laptop before the first real run: a fake registry, a fake `kubectl`, a script that reads the Jenkinsfile and runs its shell lines. They are cheap, and they find mistakes (this doc's `post` order mistake was found by one of them, [section 10](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback)). They must be labelled, because a green run of a stand-in proves less than a green run of the real thing.

### Technical deep dive: all of them ran, none of them is the real thing

**1. The stand-in runner `tools/run_stage.py`.** It reads the real Jenkinsfile, finds the stages and runs the `sh` lines of each stage, in order, in a workspace folder.

```
  1  #!/usr/bin/env python3
  2  """
  3  a small stand-in runner for the Jenkinsfile of this folder. it is NOT Jenkins.
  4  what it does: reads the Jenkinsfile, and runs the sh steps of each stage, in order, in a workspace folder,
  5  with the same environment variables Jenkins would set (BUILD_NUMBER, BUILD_TAG, GIT_COMMIT, ...).
  6  what it does not do: it does not run Groovy, it ignores when/options/agent/input, it has no queue, no agents,
  7  no plugins and no credentials. lines that need a registry (docker login, docker push) are replaced by an echo.
  8  usage: run_stage.py --workspace DIR --repo URL --build-number N [--env K=V ...] [--stages "Install,Lint"] [--log-dir DIR]
  9  """
 10  import argparse, os, re, subprocess, sys, shutil, time
 11
 12  ap = argparse.ArgumentParser()
 13  ap.add_argument("--jenkinsfile", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Jenkinsfile"))
 14  ap.add_argument("--workspace", required=True)
 15  ap.add_argument("--repo", required=True, help="git url of the repository (a local bare repo here)")
 16  ap.add_argument("--branch", default="main")
 17  ap.add_argument("--ref", default="", help="check out this commit or tag instead of the head of the branch")
 18  ap.add_argument("--build-number", required=True)
 19  ap.add_argument("--env", action="append", default=[], help="KEY=VALUE, overrides the environment block")
 20  ap.add_argument("--stages", default="", help="comma separated stage names, default all")
 21  ap.add_argument("--skip", default=r"^\s*(docker login|docker push|docker logout)|\bdocker login\b", help="regex of lines replaced by an echo")
 22  ap.add_argument("--copy-into-workspace", action="append", default=[], help="SRC:DEST copied after checkout (files that are not in git)")
 23  ap.add_argument("--log-dir", default="")
 24  a = ap.parse_args()
 25
 26  text = open(a.jenkinsfile).read()
 27  overrides = dict(e.split("=", 1) for e in a.env)
 28
 29  def match_brace(s, i):
 30      """index of the } that closes the { at s[i]"""
 31      depth = 0
 32      for j in range(i, len(s)):
 33          if s[j] == "{": depth += 1
 34          elif s[j] == "}":
 35              depth -= 1
 36              if depth == 0: return j
 37      raise ValueError("unbalanced braces")
 38
 39  def block_after(s, pattern, start=0):
 40      m = re.compile(pattern).search(s, start)
 41      if not m: return None
 42      i = s.index("{", m.end() - 1)
 43      return s[i + 1:match_brace(s, i)], m.start()
 44
 45  # environment: parameters, then the environment block, then overrides
 46  env = dict(os.environ)
 47  ws = os.path.abspath(a.workspace)
 48  env.update({"BUILD_NUMBER": a.build_number, "JOB_NAME": "accounts-api-pipeline", "WORKSPACE": ws,
 49              "BUILD_TAG": f"jenkins-accounts-api-pipeline-{a.build_number}", "BUILD_URL": f"http://jenkins.example.com/job/accounts-api-pipeline/{a.build_number}/",
 50              "GIT_URL": a.repo, "GIT_BRANCH": f"origin/{a.branch}", "CI": "true"})
 51  params = re.findall(r"string\(name: '(\w+)', defaultValue: '([^']*)'", text)
 52  for k, v in params: env[k] = v
 53  def expand(s):
 54      return re.sub(r"\$\{(\w+)\}", lambda m: env.get(m.group(1), ""), s)
 55  envblock = block_after(text, r"\benvironment\s*\{")[0]
 56  for line in envblock.splitlines():
 57      m = re.match(r"\s*(\w+)\s*=\s*(\"([^\"]*)\"|'([^']*)')\s*$", line)
 58      if m:
 59          env[m.group(1)] = expand(m.group(3)) if m.group(3) is not None else m.group(4)
 60  env.update(overrides)
 61
 62  # the stages
 63  stages_block, _ = block_after(text, r"\bstages\s*\{")
 64  stages = []
 65  for m in re.finditer(r"stage\('([^']+)'\)\s*\{", stages_block):
 66      i = stages_block.index("{", m.end() - 1)
 67      body = stages_block[i + 1:match_brace(stages_block, i)]
 68      pm = re.search(r"\n\s*post\s*\{", body)           # a stage level post section is not part of the steps
 69      stages.append((m.group(1), body[:pm.start()] if pm else body))
 70  final_post = block_after(text, r"\n    post\s*\{", text.index("stages {"))[0]
 71  def post_sh(cond):
 72      b = block_after(final_post, r"\b%s\s*\{" % cond)
 73      return [] if not b else [m.group("sh3") if m.group("sh3") is not None else m.group("sh1") for m in STEP.finditer(b[0]) if m.group("sh3") is not None or m.group("sh1") is not None]
 74
 75  STEP = re.compile(r"(?P<checkout>checkout scm)|env\.(?P<var>\w+)\s*=\s*sh\(returnStdout: true, script: '(?P<rs>[^']*)'\)\.trim\(\)|sh\s+'''(?P<sh3>.*?)'''|sh\s+'(?P<sh1>[^'\n]*)'", re.S)
 76  SKIP = re.compile(a.skip)
 77  log_lines = []
 78  def out(s=""):
 79      print(s, flush=True); log_lines.append(s)
 80
 81  def run_sh(script, stage):
 82      script = script.replace("\\\n", "")          # groovy: a backslash at the end of a line inside a quoted string joins the lines
 83      script = "\n".join(l for l in script.strip("\n").splitlines())
 84      kept = []
 85      for l in script.splitlines():
 86          kept.append(f'echo "[stand-in runner] not run here (no registry): {l.strip()}"' if SKIP.search(l) else l)
 87      script = "\n".join(kept)
 88      out("[Pipeline] sh")
 89      p = subprocess.Popen(["/bin/sh", "-xe", "-c", script], cwd=ws, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
 90      for line in p.stdout: out(line.rstrip("\n"))
 91      return p.wait()
 92
 93  def checkout():
 94      out("[Pipeline] checkout (stand-in: git clone of the repository into the workspace)")
 95      if os.path.isdir(os.path.join(ws, ".git")):
 96          cmd = f"git fetch --tags origin && git reset --hard origin/{a.branch}"
 97      else:
 98          os.makedirs(ws, exist_ok=True); cmd = f"git clone --branch {a.branch} {a.repo} ."
 99      if a.ref: cmd += f" && git checkout -q --detach {a.ref}"
100      p = subprocess.run(cmd, shell=True, cwd=ws, env=env, capture_output=True, text=True)
101      for l in (p.stdout + p.stderr).splitlines(): out(l)
102      for pair in a.copy_into_workspace:
103          src, dest = pair.split(":", 1)
104          shutil.copytree(src, os.path.join(ws, dest), dirs_exist_ok=True)
105          out(f"[stand-in runner] copied {src} into the workspace as {dest} (not in git)")
106      env["GIT_COMMIT"] = subprocess.run(["git", "rev-parse", "HEAD"], cwd=ws, capture_output=True, text=True).stdout.strip()
107      return p.returncode
108
109  wanted = [s.strip() for s in a.stages.split(",") if s.strip()]
110  failed = None
111  t0 = time.time()
112  out(f"[stand-in runner, not Jenkins] job accounts-api-pipeline, build #{a.build_number}, workspace {ws}")
113  for name, body in stages:
114      if wanted and name not in wanted: continue
115      out(f"[Pipeline] {{ ({name})")
116      t = time.time(); rc = 0
117      for m in STEP.finditer(body):
118          if m.group("checkout"): rc = checkout()
119          elif m.group("var"):
120              r = subprocess.run(["/bin/sh", "-c", m.group("rs")], cwd=ws, env=env, capture_output=True, text=True)
121              env[m.group("var")] = r.stdout.strip(); rc = r.returncode
122              out(f"[Pipeline] env.{m.group('var')} = {env[m.group('var')]}  (from: {m.group('rs')})")
123          else:
124              rc = run_sh(m.group("sh3") if m.group("sh3") is not None else m.group("sh1"), name)
125          if rc: break
126      out(f"[Pipeline] }} ({name}) {'FAILED' if rc else 'ok'} in {time.time() - t:.1f}s")
127      if rc:
128          failed = name; break
129  for cond in ["always"] + (["failure"] if failed else ["success"]) + ["cleanup"]:   # the order Jenkins documents: always first, cleanup last
130      sh_list = post_sh(cond)
131      if sh_list: out(f"[Pipeline] post {cond}")
132      for s in sh_list: run_sh(s, "post " + cond)
133  out(f"[stand-in runner] finished: {'FAILURE in stage ' + failed if failed else 'SUCCESS'} after {time.time() - t0:.1f}s")
134  if a.log_dir:
135      os.makedirs(a.log_dir, exist_ok=True)
136      open(os.path.join(a.log_dir, f"build_{a.build_number}.log"), "w").write("\n".join(log_lines) + "\n")
137  sys.exit(1 if failed else 0)
```

**What each part does:**

- Lines 1 to 9 are the docstring: **"it is NOT Jenkins"**, what it does and what it does not do. Line 10 imports the standard library only.
- Lines 12 to 24 define the arguments: the Jenkinsfile (default: the one in the folder above), the workspace, the repository address, the branch, an optional `--ref` (a tag or commit to check out instead of the branch head), the build number, `--env KEY=VALUE` overrides (used for the machine-specific values), `--stages` to run only some stages, `--skip` (a regular expression of lines replaced by an echo: the default is the three registry commands), `--copy-into-workspace` (the wheels folder, which is not in git) and `--log-dir`.
- Lines 26 to 43 read the file and define two helpers that find the closing brace of a block (`match_brace`) and the text between the braces after a pattern (`block_after`). This is plain text matching, **not** a Groovy parser.
- Lines 45 to 60 build the environment the way Jenkins would: `BUILD_NUMBER`, `JOB_NAME`, `WORKSPACE`, `BUILD_TAG`, `BUILD_URL`, `GIT_URL`, `GIT_BRANCH` (line 50 sets `origin/<branch>`, the form the `when` conditions compare with), the default values of the `parameters`, then the `environment` block (lines 56 to 59: simple `NAME = 'value'` or `NAME = "...${VAR}..."` lines) and finally the overrides.
- Lines 62 to 70 cut the file into its stages and find the final `post` block; lines 71 to 73 pick the `sh` steps of one post condition.
- Line 75 is the one regular expression that recognises the steps it can run: `checkout scm`, `env.X = sh(returnStdout: true, script: '...').trim()`, `sh '''...'''` and `sh '...'`. **Everything else is ignored**: `withCredentials`, `when`, `options`, `input`, `junit`, `slackSend` and `mail` are not executed. That is why a green run of this runner says nothing about them.
- Lines 81 to 91 run one shell block: line 82 joins lines that end with a backslash (what Groovy does, [section 3](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#3-how-the-pipeline-was-run-here-the-demo-repository-and-the-stand-in-runner)), lines 85 to 87 replace the lines that match `--skip` by an echo, and line 89 runs the result with `/bin/sh -xe`, in the workspace, with the environment, merging the error output into the output.
- Lines 93 to 107 are the stand-in for `checkout scm`: a `git clone` of the repository (or a `fetch` and `reset` when the workspace exists), the optional `--ref`, the copy of the wheels folder, and `GIT_COMMIT` from `git rev-parse HEAD`.
- Lines 109 to 128 are the main loop: print `{ (Stage)`, run the steps until one fails, print `} (Stage) ok in Xs` or `FAILED`. Line 129 runs the post conditions **in the order Jenkins documents**: `always`, then `failure` or `success`, then `cleanup` (the order was corrected after the finding of [section 10](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_5.md#10-failure-handling-notifications-and-rollback); before it, this line ran `failure` before `always`). Lines 133 to 137 print the summary, write the log and exit with 1 on a failure.

**2. The stand-in `kubectl` `tools/stub-bin/kubectl`.** It is put first on the `PATH` of the deploy stage. It is **not Kubernetes and not kubectl**.

```
 1  #!/usr/bin/env python3
 2  """
 3  STAND-IN, NOT kubectl and NOT Kubernetes. a tiny state machine that accepts the three commands ci/deploy.sh uses
 4  (set image, rollout status, rollout undo) so the shell logic of the deploy script can be run for real.
 5  the text it prints copies the shapes shown on kubernetes.io (set image, rollout status); the words of the undo line and of the timeout error were not checked against a real kubectl. it is not produced by a cluster.
 6  state is kept in a json file; FAKE_ROLLOUT=fail makes the newest revision never become ready.
 7  """
 8  import json, os, sys
 9  state_file = os.environ.get("FAKE_KUBECTL_STATE", "/tmp/stub-kubectl-state.json")
10  args = sys.argv[1:]
11  ns = args[args.index("-n") + 1] if "-n" in args else "default"
12  st = json.load(open(state_file)) if os.path.exists(state_file) else {}
13  revs = st.setdefault(ns, ["artifactory.example.com/docker-virtual/accounts-api:40-aaaaaaa"])
14  print("[stand-in kubectl, not Kubernetes]", " ".join(args), file=sys.stderr)
15  rest = [x for x in args if x not in ("-n", ns)]
16  if rest[:2] == ["set", "image"]:
17      image = rest[3].split("=", 1)[1]
18      revs.append(image)
19      print(f"deployment.apps/accounts-api image updated")
20  elif rest[:2] == ["rollout", "status"]:
21      bad = os.environ.get("FAKE_ROLLOUT") == "fail" and revs[-1].endswith(os.environ.get("FAKE_BAD_TAG", "BAD"))
22      if bad:
23          print('Waiting for rollout to finish: 1 out of 3 new replicas have been updated...')
24          print("error: timed out waiting for the condition")
25          json.dump(st, open(state_file, "w")); sys.exit(1)
26      print('Waiting for rollout to finish: 1 out of 3 new replicas have been updated...')
27      print('deployment "accounts-api" successfully rolled out')
28  elif rest[:2] == ["rollout", "undo"]:
29      if len(revs) > 1: revs.pop()
30      print("deployment.apps/accounts-api rolled back")
31  else:
32      print("stand-in kubectl: command not supported", file=sys.stderr); sys.exit(2)
33  print(f"[stand-in kubectl] the deployment in {ns} now runs {revs[-1]}", file=sys.stderr)
34  json.dump(st, open(state_file, "w"))
```

**What each part does:**

- Lines 2 to 7 are the docstring: it accepts three commands, keeps a state file, copies the **shapes** of the documented outputs and admits that the words of the undo line and of the timeout error were not checked against a real `kubectl`. `FAKE_ROLLOUT=fail` makes the newest revision never become ready.
- Lines 9 to 13 read the arguments, find the namespace after `-n`, load the state (a list of image names per namespace, with a made-up first revision `40-aaaaaaa`).
- Line 14 prints the label `[stand-in kubectl, not Kubernetes]` and the arguments to the error output, so every deploy log says what it was.
- Lines 16 to 19: `set image` adds the new image to the list and prints the documented line. Lines 20 to 27: `rollout status` prints the progress line, then either the timeout error (exit code 1, when the failure switch is on and the newest revision ends with the bad tag) or the success line. Lines 28 to 30: `rollout undo` drops the newest revision. Lines 31 and 32: anything else is refused with exit code 2. Lines 33 and 34 print and save the state.

**3. The demo repository script `tools/make_demo_repo.sh`.** It builds the stand-in for GitHub: a bare repository and a working copy, and six commits.

```
 1  #!/usr/bin/env bash
 2  # builds the stand-in for github on this machine: a bare git repository plus a working copy with six commits
 3  # usage: make_demo_repo.sh SERIES_ROOT TARGET_DIR      (TARGET_DIR is under /tmp)
 4  set -euo pipefail
 5  root="$1"; target="$2"
 6  overlay="$root/out/devops/jenkins/accounts-api-pipeline"
 7  rm -rf "$target"; mkdir -p "$target"
 8  git init -q --bare -b main "$target/accounts-api.git"
 9  git clone -q "$target/accounts-api.git" "$target/work" 2>/dev/null
10  cd "$target/work"
11  # the Jenkinsfile of the folder is the last version; earlier commits had two older stages, rebuilt here with a small patch
12  old_jenkinsfile() {   # $1 = old or new approval stage, $2 = old (post always) or new (post cleanup)
13  python3 - "$overlay/Jenkinsfile" "$1" "$2" <<'PY'
14  import sys
15  text = open(sys.argv[1]).read()
16  if sys.argv[2] == "old":
17      a = text.index("        stage('Approve prod') {"); b = text.index("        stage('Deploy to prod') {")
18      text = text[:a] + """        stage('Approve prod') {
19              when { expression { env.GIT_BRANCH == 'origin/main' } }
20              agent none
21              options { timeout(time: 1, unit: 'HOURS') }
22              steps {
23                  input message: "Deploy ${env.IMAGE_TAG} to accounts-prod?", ok: 'Deploy', submitter: 'release-managers'
24              }
25          }
26
27  """ + text[b:]
28  if sys.argv[3] == "old":
29      a = text.index("\n    post {\n") + 1
30      text = text[:a] + """    post {
31          always {
32              sh '''
33                  docker rm -f "$PG_NAME" "$SMOKE_NAME" || true
34                  docker image rm "$IMAGE:$IMAGE_TAG" || true
35              '''
36          }
37          success {
38              slackSend channel: '#accounts-ci', color: 'good',
39                        message: "OK ${env.JOB_NAME} ${env.IMAGE_TAG} (${env.BUILD_URL})"
40          }
41          failure {
42              sh 'docker logs --tail 30 "$PG_NAME" || true'
43              mail to: 'accounts-team@example.com',
44                   subject: "FAILED ${env.JOB_NAME} #${env.BUILD_NUMBER}",
45                   body: "See ${env.BUILD_URL}console"
46              slackSend channel: '#accounts-ci', color: 'danger',
47                        message: "FAILED ${env.JOB_NAME} ${env.IMAGE_TAG} (${env.BUILD_URL})"
48          }
49      }
50  }
51  """
52  sys.stdout.write(text)
53  PY
54  }
55  git config user.name "Ani Example"; git config user.email "ani@example.com"
56
57  # commit 1: the app, its tests and the pipeline files, as they were first imported
58  cp -r "$root/shared/accounts-ctx/app" app
59  cp -r "$root/shared/accounts-tests" tests
60  find . -name __pycache__ -prune -exec rm -rf {} +
61  cp "$root/shared/accounts-ctx/requirements.txt" requirements.txt
62  old_jenkinsfile old old > Jenkinsfile
63  for f in .dockerignore requirements-dev.txt pytest.ini; do cp "$overlay/$f" .; done
64  # the two Dockerfiles and the smoke test of commits 1 to 4 do not have the init_db.py lines yet (commit 5 adds them)
65  for f in Dockerfile Dockerfile.offline; do grep -v "init_db" "$overlay/$f" > "$f"; done
66  cp -r "$overlay/ci" ci
67  grep -v "init_db" "$overlay/ci/smoke_test.sh" | cat -s > ci/smoke_test.sh; chmod +x ci/smoke_test.sh
68  grep -v "^pythonpath" "$overlay/pytest.ini" > pytest.ini   # the first import did not have the pythonpath line yet
69  printf '.venv/\nreports/\nwheels/\n__pycache__/\n.ruff_cache/\n.pytest_cache/\n' > .gitignore
70  git add -A && git commit -q -m "import the accounts api, its tests and the pipeline files"
71  git tag first-import
72
73  # commit 2: ruff configuration for the fastapi idiom, and the three findings it can fix by itself
74  cp "$overlay/pyproject.toml" .
75  "${RUFF:-ruff}" check app tests --select UP017 --fix -q || true
76  git add -A && git commit -q -m "lint: configure ruff for fastapi, use datetime.UTC"
77  git tag lint-config
78
79  # commit 3: the one finding that only showed up after target-version was set to py313
80  "${RUFF:-ruff}" check app tests --select UP043 --fix -q || true
81  git add -A && git commit -q -m "lint: drop the default type argument of AsyncGenerator"
82  git tag lint-clean
83
84  # commit 4: pytest could not import the app package when started as the pytest command
85  cp "$overlay/pytest.ini" pytest.ini
86  git add -A && git commit -q -m "tests: put the repository root on the python path"
87
88  # commit 5: the image carries init_db.py (asked for by the Kubernetes Job of doc 13) and the smoke test runs it once
89  cp "$root/shared/accounts-ctx/init_db.py" init_db.py
90  cp "$overlay/Dockerfile" "$overlay/Dockerfile.offline" .
91  cp "$overlay/ci/smoke_test.sh" ci/smoke_test.sh
92  old_jenkinsfile new old > Jenkinsfile
93  git add -A && git commit -q -m "image: copy init_db.py into /code, check it in the smoke test, approval with the input directive"
94
95  # commit 6: the containers are removed in post cleanup, which runs after the failure steps (they print the database log)
96  cp "$overlay/Jenkinsfile" Jenkinsfile
97  git add -A && git commit -q -m "pipeline: remove the containers in post cleanup, after the failure steps have read their log"
98  git push -q origin main --tags
99  git log --oneline
```

**What each part does:**

- Lines 1 to 10 take the series root and a target folder, create a **bare** repository (the kind a server holds) and a clone to work in. Lines 11 to 54 are the function `old_jenkinsfile`: the Jenkinsfile of the folder is the **last** version, and two older versions of it existed (the first approval stage written as a step, and the clean-up in `post always`), so the function rebuilds them by replacing two blocks with a small Python program (lines 14 to 52). It is there so the six commits are reproducible.
- Lines 57 to 71, **commit 1** (`first-import`): the app and the tests from the shared folders, the pipeline files, and the older versions of the Dockerfiles, the smoke test and `pytest.ini` (`grep -v` removes the lines that later commits add).
- Lines 73 to 77, **commit 2** (`lint-config`): the ruff settings and the three automatic fixes (`--select UP017 --fix`). Lines 79 to 82, **commit 3** (`lint-clean`): the one more automatic fix (`UP043`). Lines 84 to 86, **commit 4**: the `pythonpath` line of `pytest.ini`.
- Lines 88 to 93, **commit 5**: `init_db.py`, the two Dockerfiles and the smoke test with their new lines, and the Jenkinsfile with the `input` directive. Lines 95 to 97, **commit 6**: the final Jenkinsfile (`post cleanup`). Lines 98 and 99 push and print the log.

The script was **run again into a second folder** after the last commit and the tree of every one of the six commits was compared with the repository used for the builds: all six were identical (the commit ids differ, because the dates differ; the content does not). The demo repository of the captures was not recreated, so the commit ids in this doc (`96e26a9`, `471977d`, `9ea027e`, `1dcebe6`, `7ee502b`, `e8adbd6`) are those of the real runs.

**4. Running the Jenkinsfile in doc 14's runner, `tools/run_in_minirunner.sh`.**

```
 1  #!/usr/bin/env bash
 2  # runs the real Jenkinsfile as Groovy in doc 14's minirunner (a stand-in for Jenkins, not Jenkins)
 3  # only the environment values that depend on this machine are changed in a copy of the file (container names get the d16- prefix, offline pip, stand-in images)
 4  # usage: run_in_minirunner.sh WORKSPACE [DEMO_GIT_BRANCH] [minirunner options...]
 5  set -u
 6  here="$(cd "$(dirname "$0")/.." && pwd)"
 7  mr="$here/../minirunner/run.sh"
 8  ws="$1"; branch="${2:-origin/main}"; shift; shift 2>/dev/null
 9  copy="$(mktemp -d /tmp/d16-mr-XXXX)/Jenkinsfile"
10  sed -e "s|PG_NAME     = \"pg-\${BUILD_TAG}\"|PG_NAME     = \"d16-pg-\${BUILD_TAG}\"|" \
11      -e "s|SMOKE_NAME  = \"smoke-\${BUILD_TAG}\"|SMOKE_NAME  = \"d16-smoke-\${BUILD_TAG}\"|" \
12      -e "s|PG_IMAGE    = 'postgres:16'|PG_IMAGE    = 'pgbase:1'|" \
13      -e "s|defaultValue: 'Dockerfile'|defaultValue: 'Dockerfile.offline'|" "$here/Jenkinsfile" > "$copy"
14  echo "differences from the real Jenkinsfile:"; diff "$here/Jenkinsfile" "$copy"
15  export DEMO_REPO_URL=/tmp/d16-repo/accounts-api.git DEMO_REF="${DEMO_REF:-main}" DEMO_GIT_BRANCH="$branch"
16  export PG_ISREADY=/usr/lib/postgresql/16/bin/pg_isready PIP_NO_INDEX=1 PIP_FIND_LINKS="wheels /tmp/d16-devwheels" PIP_DISABLE_PIP_VERSION_CHECK=1
17  # the minirunner drops every env.X assignment at the end of a stage (Jenkins keeps them for the rest of the run, as far as the docs say),
18  # so the values the Checkout stage computes are exported from outside here, and the Jenkinsfile assigns the same values again
19  n="$(cat /tmp/minirunner-home/jobs/accounts-api-pipeline/nextBuildNumber 2>/dev/null || echo 1)"
20  export GIT_COMMIT="$(git --git-dir=/tmp/d16-repo/accounts-api.git rev-parse "${DEMO_REF}")"
21  export GIT_BRANCH="$branch" IMAGE_TAG="$n-${GIT_COMMIT:0:7}"
22  echo "exported from outside: GIT_COMMIT=$GIT_COMMIT GIT_BRANCH=$GIT_BRANCH IMAGE_TAG=$IMAGE_TAG"
23  mkdir -p "$ws"; cp -r "$here/../../../../shared/accounts-ctx/wheels" "$ws/wheels"
24  exec "$mr" --job accounts-api-pipeline --workspace "$ws" --lib "$here/tools/minirunner-lib" "$@" "$copy"
```

**What each part does:** lines 2 to 4 say what it is and how to use it. Line 5 is `set -u` (unset variables are errors). Lines 6 and 7 find the folder and doc 14's runner. Line 8 takes the workspace and the branch name (default `origin/main`; `origin/dev` makes the `when` conditions skip push and deploy). Lines 9 to 13 make a **copy** of the Jenkinsfile with four values changed: the container names get the prefix `d16-` (the shared engine's rule), the database image is the stand-in `pgbase:1`, and the default Dockerfile is the offline one. Line 14 prints the difference between the real file and the copy, so the changes are visible in every log. Lines 15 and 16 export where the repository is and the pip and `pg_isready` settings of this machine. Lines 17 to 22 work around a limit of the runner (it forgets `env.X` assignments at the end of a stage, as the comment says): the tag and the commit are computed outside and exported. Line 23 copies the wheels folder into the workspace. Line 24 starts the runner with the three stand-in steps in `minirunner-lib`.

The three stand-in steps for the runner (`--lib` folder), each a few lines:

```
 1  // STAND-IN for the checkout step, for doc 14's minirunner (loaded with --lib). not the Jenkins git plugin.
 2  // clones the demo repository (a bare repo on this machine) into the workspace and sets the variables the git plugin sets
 3  def call(Object scm) {
 4      String repo = env.DEMO_REPO_URL
 5      String ref = env.DEMO_REF ?: 'main'
 6      // git init + fetch works in a workspace that already holds files (the wheels folder is not in git)
 7      sh "git init -q -b main . 2>/dev/null; git remote get-url origin >/dev/null 2>&1 || git remote add origin ${repo}; git fetch -q --tags origin && git checkout -q --detach ${ref == 'main' ? 'origin/main' : ref}"
 8      env.GIT_COMMIT = sh(returnStdout: true, script: 'git rev-parse HEAD').trim()
 9      env.GIT_BRANCH = env.DEMO_GIT_BRANCH ?: 'origin/main'
10      env.GIT_URL = repo
11  }
```

```
1  // STAND-IN for the mail step: prints what would be sent, sends nothing
2  def call(Map args) { echo "[stand-in] mail to ${args.to}, subject: ${args.subject}" }
```

```
1  // STAND-IN for the Slack plugin step: prints what would be sent, sends nothing
2  def call(Map args) { echo "[stand-in] slackSend to ${args.channel} (${args.color}): ${args.message}" }
```

**What each part does:** `checkout.groovy` is the stand-in for `checkout scm` (lines 3 to 10): it clones the demo repository into the workspace (a `git init` and `fetch` works in a folder that already holds the wheels), then sets `GIT_COMMIT`, `GIT_BRANCH` and `GIT_URL` as the git plugin would. `mail.groovy` and `slackSend.groovy` are one line each: they print the message that **would** be sent (`[stand-in] mail to ..., subject: ...` and `[stand-in] slackSend to ...`) and send nothing. A file in `vars/` becomes a step with the name of the file ([doc 15 section 10](15%20the%20jenkinsfile_4.md#10-shared-libraries-and-multibranch-pipelines)).

**5. The Groovy checks: `tools/groovy_syntax_check.sh`, `groovy_syntax_check.groovy`, `continuation.groovy`.**

```
1  #!/usr/bin/env bash
2  # usage: groovy_syntax_check.sh FILE     uses the groovy jar that ships inside gradle (no jenkins needed)
3  G=/opt/gradle/lib
4  CP="$G/groovy-3.0.25.jar:$G/groovy-templates-3.0.25.jar:$G/groovy-xml-3.0.25.jar:$G/asm-9.8.jar:$G/asm-commons-9.8.jar:$G/asm-tree-9.8.jar"
5  exec java -cp "$CP" groovy.ui.GroovyMain "$(dirname "$0")/groovy_syntax_check.groovy" "$1" 2> >(grep -v "Picked up" >&2)
```

```
 1  // compiles a file up to the syntax tree stage: finds syntax errors, runs nothing
 2  import org.codehaus.groovy.control.*
 3  def f = new File(args[0])
 4  def cu = new CompilationUnit()
 5  cu.addSource(f.name, f.text)
 6  try {
 7      cu.compile(Phases.CONVERSION)
 8      println "groovy syntax OK: " + f.name
 9  } catch (Exception e) {
10      println "groovy syntax ERROR: " + e.message
11      System.exit(1)
12  }
```

```
1  def s = '''echo one \
2      two
3  echo three'''
4  println s.split("\n").size() + " line(s):"
5  println s
```

**What each part does:** the shell file runs the Groovy jar that ships inside Gradle (`/opt/gradle/lib` on this machine; the file names in the class path are the jars it needs) on the Groovy script, passing the file to check; the `grep -v` hides a harmless start-up notice. The Groovy script compiles the file only up to the syntax-tree phase (`Phases.CONVERSION`), prints `groovy syntax OK` or the error and exits with 1: **it finds syntax errors and runs nothing**. `continuation.groovy` is the five-line proof of [section 3](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#3-how-the-pipeline-was-run-here-the-demo-repository-and-the-stand-in-runner) point 3: a triple-quoted string with a backslash at the end of the first line, printed with its number of lines.

**6. The two demo scripts of the webhook section.**

```
 1  #!/usr/bin/env bash
 2  # starts the receiver (stub mode), sends real signed and tampered requests, prints what came back
 3  # usage: webhook_demo.sh PYTHON_WITH_FASTAPI PORT
 4  set -u
 5  PY="$1"; PORT="$2"
 6  here="$(cd "$(dirname "$0")/.." && pwd)"; rcv="$here/webhook-receiver"; pl="$here/payloads"
 7  export GITHUB_WEBHOOK_SECRET="whsec-not-real-test-only"; export TRIGGER_STUB_LOG=/tmp/d16-trigger-stub.log
 8  rm -f "$TRIGGER_STUB_LOG"
 9  ( cd "$rcv" && exec "$PY" -m uvicorn receiver:app --port "$PORT" --log-level warning ) &
10  pid=$!
11  trap 'kill $pid 2>/dev/null' EXIT
12  for i in $(seq 1 30); do curl -s "http://127.0.0.1:$PORT/healthz" >/dev/null && break; sleep 0.3; done
13  send() { echo "\$ sign_and_send $*"; "$PY" "$rcv/sign_and_send.py" "http://127.0.0.1:$PORT/github-webhook" "$@"; echo; }
14  send "$pl/ping.json" ping d-0001
15  send "$pl/push_main.json" push d-0002
16  send "$pl/push_main.json" push d-0002
17  send "$pl/push_main.json" push d-0003 --tamper
18  send "$pl/push_main.json" push d-0004 --bad-secret
19  send "$pl/push_main.json" push d-0005 --no-signature
20  send "$pl/push_feature.json" push d-0006
21  send "$pl/push_deleted.json" push d-0007
22  send "$pl/push_main.json" issues d-0008
23  echo "\$ cat \$TRIGGER_STUB_LOG   (what the stub trigger wrote)"; cat "$TRIGGER_STUB_LOG"
```

```
 1  #!/usr/bin/env bash
 2  # the receiver in real trigger mode, talking to the fake jenkins stand-in (a real http call, a fake jenkins)
 3  # usage: webhook_demo_jenkins.sh PYTHON FAKE_PORT RECEIVER_PORT
 4  set -u
 5  PY="$1"; FP="$2"; RP="$3"
 6  here="$(cd "$(dirname "$0")/.." && pwd)"; rcv="$here/webhook-receiver"; pl="$here/payloads"
 7  export GITHUB_WEBHOOK_SECRET="whsec-not-real-test-only"
 8  export JENKINS_URL="http://127.0.0.1:$FP" JENKINS_USER=ci-bot JENKINS_API_TOKEN=made-up-api-token JENKINS_JOB_TOKEN=made-up-job-token
 9  ( cd "$rcv" && exec "$PY" -m uvicorn receiver:app --port "$RP" --log-level warning ) & rpid=$!
10  trap 'kill $rpid $fpid 2>/dev/null' EXIT
11  for i in $(seq 1 30); do curl -s "http://127.0.0.1:$RP/healthz" >/dev/null && break; sleep 0.3; done
12  send() { echo "\$ sign_and_send $(basename "$1") $2 $3"; "$PY" "$rcv/sign_and_send.py" "http://127.0.0.1:$RP/github-webhook" "$@"; echo; }
13  echo "--- jenkins is down: the receiver cannot trigger"
14  send "$pl/push_main.json" push d-1001
15  echo "--- jenkins (fake) is up; github redelivers the same delivery id"
16  "$PY" "$rcv/fake_jenkins.py" "$FP" & fpid=$!
17  sleep 1
18  send "$pl/push_main.json" push d-1001
19  echo "--- the same delivery once more"
20  send "$pl/push_main.json" push d-1001
```

**What each part does:** both start the receiver with `uvicorn` in the background, remember its process id and kill it when the script exits (`trap`), and wait up to 30 tries for `/healthz`. `webhook_demo.sh` (stub mode) sends nine requests with `sign_and_send.py` and prints the stub log; the `send` function prints the command it is about to run, then runs it. `webhook_demo_jenkins.sh` sets the Jenkins address, user, API token and job token (all made up), starts the receiver, sends one push while Jenkins is down, then starts `fake_jenkins.py` and sends the **same** delivery id again, then once more. The outputs are in [section 8](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#8-the-webhook-from-github-to-jenkins-and-the-signature-check) points 7 and 9.

**7. What is not in this list.** The webhook receiver, its test file, the two small helpers `sign_and_send.py` and `fake_jenkins.py` and the four payloads are shown in [section 8](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_4.md#8-the-webhook-from-github-to-jenkins-and-the-signature-check); the Jenkinsfile, the Dockerfiles, `.dockerignore`, the settings files and the four scripts of `ci/` are shown where the stage that uses them is explained ([section 1](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md#1-what-doc-16-adds-and-where-it-lives-the-folder-after-doc-16) has the table). `init_db.py` is not a file of this folder: it is the schema script of [doc 04 section 4](04%20docker%20compose_2.md#4-the-accounts-api-with-postgresql-line-by-line), copied from there.

### Connecting back

The simple version said these files are scaffolding, each saying what it is not. The runner says "it is NOT Jenkins" and lists what it ignores; the stub `kubectl` prints its label on every line; the demo repository script is reproducible (six identical trees); and the one real finding that scaffolding produced, the order of the `post` blocks, is the best argument for keeping it, and for labelling it.
