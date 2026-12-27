# 15 — The Jenkinsfile, part 5 of 5: the stand-in tools in full, what was captured, and the questions

Every log in this doc was printed by two small tools that stand in for Jenkins, because a real Jenkins could not be obtained on the machine that wrote these docs ([doc 14 section 7](14%20cicd%20and%20jenkins%20architecture_3.md#7-installing-jenkins-for-learning-and-the-first-run-set-up) shows the three blocked routes). This part prints both tools **in full**, with every block explained, so that nothing in the earlier outputs depends on code the reader cannot see ([section 11](#11-the-stand-in-tools-in-full-the-runner-and-the-checker-used-for-every-output-in-this-doc)). Then the list of what really ran, what stood in, what is copied from documentation and what was not touched ([section 12](#12-how-the-output-in-this-doc-was-actually-captured)), and the interview and practice questions ([section 13](#13-interview-questions-and-practice-questions)).

**Common questions about this part, and where each one is answered:**

- What exactly is the runner that printed the logs, and what does it not do? → [section 11](#11-the-stand-in-tools-in-full-the-runner-and-the-checker-used-for-every-output-in-this-doc)
- How does the checker find a mistake before the run? → [section 11](#11-the-stand-in-tools-in-full-the-runner-and-the-checker-used-for-every-output-in-this-doc)
- Which outputs in this doc came from real Jenkins? → [section 12](#12-how-the-output-in-this-doc-was-actually-captured) (none)
- Which statements come from the Jenkins documentation, and from which page? → [section 12](#12-how-the-output-in-this-doc-was-actually-captured)
- What would an interviewer ask about a Jenkinsfile, and where is it answered? → [section 13](#13-interview-questions-and-practice-questions)

---

## 11. The stand-in tools in full: the runner and the checker used for every output in this doc

### Simple version

Two programs were written to stand in for Jenkins. The **runner** (`minirunner.groovy`) reads a Jenkinsfile as Groovy, runs each `sh` command on the real computer, and prints a log that has the same layout as a Jenkins log. The **checker** (`jenkinsfile_lint.py`) reads a Jenkinsfile as plain text and reports mistakes in its shape before anything runs. Neither is Jenkins; this section shows every line of both so a reader can see what they do and what they leave out.

### Real-life example

A flight simulator in a training school. It has real controls and a real instrument panel layout, so the pilot learns where everything is and what the numbers mean. It does not leave the ground, and it cannot show what a real storm does to the plane. A good instructor tells the student which parts of the simulator are faithful and which are not. This section is that briefing.

### Real-world use case

When an interviewer asks "did you run this pipeline?", the honest answer for this doc is "its commands ran for real on a stand-in runner; the Jenkins-specific behaviour is from the documentation". The answer is only believable if the stand-in is small enough to read, and if its limits are written down. A team that wants a quick check of a Jenkinsfile before pushing uses the same idea: a checker for the shape (a real one is the Jenkins command-line linter, which needs a running Jenkins) and a way to run the shell steps locally.

### Technical deep dive

**1. What the two tools are, in one table.**

| tool | language | what it does for real | what it does **not** do |
|---|---|---|---|
| `run.sh` | shell | starts Java with the Groovy jars that ship inside Gradle | nothing else |
| `minirunner.groovy` | Groovy 3 on Java | parses the Jenkinsfile as Groovy; runs every `sh` for real with `sh -xe`; prints `[Pipeline]` markers; masks bound secrets; runs `post` conditions; reads a library folder | no web page, no queue, no agents, no plugins, no sandbox, no restart, no `failFast`, no `tools`, no `triggers`, no Docker agent (it prints a note and uses the host shell) |
| `jenkinsfile_lint.py` | Python 3 | reads the file as text and checks brackets, the top-level shape, names of directives and conditions | does not run Groovy, does not know if a step exists or a plugin is installed |

**2. A rule to remember: who wrote a line.** In a log, a line that starts with `[Pipeline]` has the layout of a real Jenkins log, and a line that starts with `[minirunner]` is a **note of the stand-in** that real Jenkins never prints. The first line of every run says `STAND-IN, not Jenkins`. This is why the logs in [section 9](15%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures) and [section 8](15%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them) can be shown without pretending.

**3. `run.sh`: starting the runner.** This is `minirunner/run.sh`:

```
1  #!/bin/sh
2  # run.sh: start the stand-in runner with the Groovy jars that ship inside Gradle
3  # usage: run.sh [minirunner options] path/to/Jenkinsfile
4  G=${GROOVY_LIB:-/opt/gradle/lib}
5  CP="$G/groovy-3.0.25.jar:$G/groovy-templates-3.0.25.jar:$G/groovy-xml-3.0.25.jar:$G/asm-9.8.jar:$G/asm-commons-9.8.jar:$G/asm-tree-9.8.jar"
6  D=$(cd "$(dirname "$0")" && pwd)
7  exec java -Xmx256m -cp "$CP" groovy.ui.GroovyMain "$D/minirunner.groovy" "$@"
```

**What each line does:**

- Line 1: `#!/bin/sh`, the file is run by the system shell.
- Lines 2 and 3: a comment with the usage.
- Line 4: `G=${GROOVY_LIB:-/opt/gradle/lib}` sets the folder with the jars: the value of `GROOVY_LIB` if it is set, otherwise `/opt/gradle/lib` (where Gradle sits on the machine that wrote these docs). On another machine set `GROOVY_LIB` to a folder with the same jars, or point `CP` at any Groovy 3 installation.
- Line 5: builds the Java class path: the Groovy jar, its templates and XML modules, and three ASM jars (the library Groovy uses to write classes). Gradle ships Groovy 3.0.25, so no download is needed.
- Line 6: `D` is the folder of `run.sh` itself, so the script works from any directory.
- Line 7: `exec java -Xmx256m ... groovy.ui.GroovyMain minirunner.groovy "$@"`: runs the runner with a 256 MB memory cap and passes every argument on (`"$@"`). `exec` replaces the shell, so the exit code of the runner is the exit code of the script.

**4. `minirunner.groovy`: the runner, in full.** It has 481 lines; it is shown whole and explained in blocks that follow the line numbers. This is `minirunner/minirunner.groovy`:

```
  1  // minirunner.groovy: a tiny STAND-IN for Jenkins, written for the devops docs 14 to 16.
  2  // it is NOT Jenkins. a real Jenkins could not be installed on the machine that wrote the docs.
  3  // what it does: evaluates a Jenkinsfile as Groovy and runs every sh step for real with sh -xe.
  4  // what it does not do: no web page, no queue, no agents, no plugins, no sandbox, no CPS, no restart.
  5  // every line it prints that is not copied from a command starts with [Pipeline] (a layout copied from real logs)
  6  // or with [minirunner] (a note of this program, never a Jenkins message).
  7  //
  8  // run:  java -cp "$GROOVY_CP" groovy.ui.GroovyMain minirunner.groovy [options] path/to/Jenkinsfile
  9  // options: --lib DIR (folder with vars/*.groovy)  --job NAME  --workspace DIR  --param K=V  --creds FILE  --input approve|abort  --branch NAME  --timestamps
 10  import java.util.concurrent.ConcurrentHashMap
 11  import java.util.regex.Pattern
 12
 13  class Abort extends RuntimeException { boolean reported = false; Abort(String m) { super(m) } }
 14  class StepFailure extends RuntimeException { boolean reported = false; StepFailure(String m) { super(m) } }
 15
 16  class Ctx {
 17      static Map opts = [:]
 18      static Map<String, String> env = new ConcurrentHashMap<>()
 19      static Map<String, Object> params = [:]
 20      static Set<String> secrets = Collections.synchronizedSet(new LinkedHashSet<String>())
 21      static Map<String, String> creds = [:]            // id -> type|a|b
 22      static File ws
 23      static File jobDir
 24      static String result = 'SUCCESS'
 25      static Map stashes = [:]
 26      static boolean timestamps = false
 27      static File lib = null
 28      static Object libCall(String name, Object args, Steps st) {
 29          File f = lib ? new File(lib, "vars/${name}.groovy") : null
 30          if (f == null || !f.exists()) return NOLIB
 31          def cfg = new org.codehaus.groovy.control.CompilerConfiguration()
 32          cfg.scriptBaseClass = 'JenkinsfileBase'
 33          Script sc = new GroovyShell(Ctx.class.classLoader, new Binding(), cfg).parse(f)
 34          sc.steps = st
 35          st.out("[minirunner] global variable '${name}' loaded from ${f}")
 36          return sc.invokeMethod('call', args)
 37      }
 38      static final Object NOLIB = new Object()
 39      static List<String> glob(String pat) {
 40          List<String> r = []
 41          List<java.nio.file.PathMatcher> ms = [java.nio.file.FileSystems.default.getPathMatcher('glob:' + pat)]
 42          if (pat.startsWith('**/')) ms << java.nio.file.FileSystems.default.getPathMatcher('glob:' + pat.substring(3))
 43          ws.eachFileRecurse(groovy.io.FileType.FILES) { f ->
 44              def rel = ws.toPath().relativize(f.toPath())
 45              if (ms.any { it.matches(rel) }) r << f.path
 46          }
 47          return r.sort()
 48      }
 49      static List<File> globFiles(String pat) { glob(pat).collect { new File(it) } }
 50      static synchronized void log(String prefix, String line) {
 51          String m = line
 52          secrets.each { s -> if (s) m = m.replace(s, '****') }
 53          String ts = timestamps ? new java.text.SimpleDateFormat('HH:mm:ss').format(new Date()) + '  ' : ''
 54          println ts + prefix + m
 55          System.out.flush()
 56      }
 57  }
 58
 59  class EnvProxy {
 60      def getProperty(String n) { Ctx.env[n] }
 61      void setProperty(String n, Object v) { Ctx.env[n] = v?.toString() }
 62      def getAt(String n) { Ctx.env[n] }
 63      void putAt(String n, Object v) { Ctx.env[n] = v?.toString() }
 64  }
 65  class BuildProxy {
 66      String displayName = null
 67      def getProperty(String n) {
 68          switch (n) {
 69              case 'result': return Ctx.result
 70              case 'currentResult': return Ctx.result
 71              case 'number': return Ctx.env.BUILD_NUMBER as int
 72              case 'displayName': return '#' + Ctx.env.BUILD_NUMBER
 73              default: return null
 74          }
 75      }
 76      void setProperty(String n, Object v) { if (n == 'result') Ctx.result = v.toString() }
 77  }
 78
 79  class Steps {
 80      String prefix = ''
 81      List<File> cwdStack = []
 82      long deadline = 0
 83      Steps(String p = '') { prefix = p }
 84      File cwd() { cwdStack ? cwdStack.last() : Ctx.ws }
 85      void out(String s) { s.split('\n', -1).each { Ctx.log(prefix, it) } }
 86      void marker(String s) { Ctx.log(prefix, '[Pipeline] ' + s) }
 87      def getProperty(String n) {
 88          switch (n) {
 89              case 'env': return new EnvProxy()
 90              case 'params': return Ctx.params
 91              case 'currentBuild': return new BuildProxy()
 92              case 'WORKSPACE': return Ctx.ws.path
 93              default: if (Ctx.env.containsKey(n)) return Ctx.env[n]; return metaClass.getProperty(this, n)
 94          }
 95      }
 96      // ---- steps ----
 97      def echo(Object m) { marker('echo'); out(m.toString()) }
 98      def error(Object m) { marker('error'); throw new StepFailure(m.toString()) }
 99      def unstable(Object m) { marker('unstable'); out('WARNING: ' + m); if (Ctx.result == 'SUCCESS') Ctx.result = 'UNSTABLE' }
100      def sleep(Object t) { marker('sleep'); long ms = (t instanceof Map ? t.time : t) * 1000; Thread.sleep(ms) }
101      def pwd() { cwd().path }
102      def fileExists(String p) { new File(p).isAbsolute() ? new File(p).exists() : new File(cwd(), p).exists() }
103      def readFile(Object a) { marker('readFile'); String f = a instanceof Map ? a.file : a; new File(cwd(), f).text }
104      def writeFile(Map a) { marker('writeFile'); File f = new File(cwd(), a.file); f.parentFile.mkdirs(); f.text = a.text }
105      def sh(Object a) {
106          Map m = a instanceof Map ? a : [script: a.toString()]
107          marker('sh')
108          File tmpd = new File(Ctx.jobDir, 'workspace@tmp'); tmpd.mkdirs()
109          File sf = File.createTempFile('script-', '.sh', tmpd)
110          sf.text = m.script.toString() + '\n'
111          ProcessBuilder pb = new ProcessBuilder(['sh', '-xe', sf.path])
112          pb.directory(cwd())
113          pb.environment().putAll(Ctx.env)
114          if (!m.returnStdout) pb.redirectErrorStream(true)
115          Process p = pb.start()
116          StringBuffer outbuf = new StringBuffer()
117          Thread t = Thread.start {
118              try {
119                  p.inputStream.eachLine { l -> if (m.returnStdout) outbuf.append(l).append('\n') else Ctx.log(prefix, l) }
120              } catch (IOException e) { /* the process was killed by a timeout and its pipe closed: not an error of the build */ }
121          }
122          Thread t2 = null
123          if (m.returnStdout) t2 = Thread.start { try { p.errorStream.eachLine { l -> Ctx.log(prefix, l) } } catch (IOException e) { } }
124          boolean done
125          if (deadline > 0) {
126              long left = deadline - System.currentTimeMillis()
127              done = left > 0 && p.waitFor(left, java.util.concurrent.TimeUnit.MILLISECONDS)
128              if (!done) { p.descendants().forEach { it.destroyForcibly() }; p.destroyForcibly(); t.join(); sf.delete(); throw new Abort('timeout') }
129          } else { p.waitFor() }
130          t.join(); t2?.join(); sf.delete()
131          int rc = p.exitValue()
132          if (m.returnStatus) return rc
133          if (rc != 0) throw new StepFailure("script returned exit code ${rc}")
134          return m.returnStdout ? outbuf.toString() : null
135      }
136      def bat(Object a) { error("bat needs a Windows agent: this stand-in only has sh") }
137      def dir(String p, Closure c) { marker("dir"); File d = new File(p).isAbsolute() ? new File(p) : new File(cwd(), p); d.mkdirs(); cwdStack << d; try { c() } finally { cwdStack.pop() } }
138      def withEnv(List l, Closure c) {
139          marker('withEnv'); Map old = [:]
140          l.each { kv -> def (k, v) = kv.toString().split('=', 2); old[k] = Ctx.env[k]; Ctx.env[k] = v }
141          try { c() } finally { old.each { k, v -> if (v == null) Ctx.env.remove(k) else Ctx.env[k] = v } }
142      }
143      def script(Closure c) { c.resolveStrategy = Closure.DELEGATE_FIRST; c.delegate = this; c() }
144      def timestamps(Closure c) { boolean o = Ctx.timestamps; Ctx.timestamps = true; try { c() } finally { Ctx.timestamps = o } }
145      def timeout(Map a, Closure c) {
146          marker('timeout')
147          long ms = ['SECONDS': 1000L, 'MINUTES': 60000L, 'HOURS': 3600000L].get(a.unit ?: 'MINUTES') * (a.time as long)
148          long old = deadline; deadline = System.currentTimeMillis() + ms
149          try { c() } catch (Abort e) { out("Cancelling nested steps due to timeout"); throw e } finally { deadline = old }
150      }
151      def retry(int n, Closure c) {
152          marker('retry')
153          for (int i = 1; i <= n; i++) {
154              try { c(); return } catch (StepFailure e) {
155                  out("ERROR: " + e.message)
156                  if (i == n) throw e
157                  out("Retrying")
158              }
159          }
160      }
161      def input(Object a) {
162          marker('input')
163          String msg = a instanceof Map ? a.message : a
164          out("Input requested: " + msg)
165          out("[minirunner] a real Jenkins pauses here until a person clicks Proceed or Abort. This runner answers with --input ${Ctx.opts.input}")
166          if (Ctx.opts.input == 'abort') throw new Abort('input aborted')
167          out("Approved by stand-in")
168      }
169      def archiveArtifacts(Object a) {
170          marker('archiveArtifacts'); String pat = a instanceof Map ? a.artifacts : a
171          File dest = new File(Ctx.jobDir, "builds/${Ctx.env.BUILD_NUMBER}/archive"); dest.mkdirs()
172          int n = 0
173          Ctx.glob(pat).each { f -> File src = new File(f); File t = new File(dest, Ctx.ws.toPath().relativize(src.toPath()).toString()); t.parentFile.mkdirs(); t.bytes = src.bytes; n++ }
174          out("Archiving artifacts")
175          if (n == 0 && !(a instanceof Map && a.allowEmptyArchive)) throw new StepFailure("No artifacts found that match the file pattern \"${pat}\". Configuration error?")
176          out("[minirunner] archived ${n} file(s) to ${dest}")
177      }
178      def stash(Map a) {
179          marker('stash'); List files = Ctx.globFiles(a.includes)
180          File d = new File(Ctx.jobDir, "stash/${a.name}"); d.deleteDir(); d.mkdirs()
181          files.each { f -> File t = new File(d, Ctx.ws.toPath().relativize(f.toPath()).toString()); t.parentFile.mkdirs(); t.bytes = f.bytes }
182          out("Stashed ${files.size()} file(s)")
183      }
184      def unstash(String name) {
185          marker('unstash'); File d = new File(Ctx.jobDir, "stash/${name}")
186          if (!d.exists()) throw new StepFailure("No such saved stash ‘${name}’")
187          d.eachFileRecurse(groovy.io.FileType.FILES) { f -> File t = new File(cwd(), d.toPath().relativize(f.toPath()).toString()); t.parentFile.mkdirs(); t.bytes = f.bytes }
188      }
189      def junit(Object a) {
190          marker('junit'); String pat = a instanceof Map ? a.testResults : a
191          int tests = 0, fails = 0
192          Ctx.glob(pat).each { f ->
193              def x = new XmlSlurper().parse(new File(f))
194              def suites = x.name() == 'testsuites' ? x.testsuite : [x]
195              suites.each { s -> tests += (s.@tests.text() ?: '0') as int; fails += ((s.@failures.text() ?: '0') as int) + ((s.@errors.text() ?: '0') as int) }
196          }
197          out("Recording test results")
198          out("[minirunner] ${tests} test(s), ${fails} failed" + (fails ? ' -> build marked UNSTABLE' : ''))
199          if (fails > 0 && Ctx.result == 'SUCCESS') Ctx.result = 'UNSTABLE'
200      }
201      // credentials bindings
202      def usernamePassword(Map a) { [kind: 'up', a: a] }
203      def string(Map a) { [kind: 'str', a: a] }
204      def file(Map a) { [kind: 'file', a: a] }
205      def withCredentials(List binds, Closure c) {
206          marker('withCredentials'); Map old = [:]; List added = []; List tmp = []
207          binds.each { b ->
208              String id = b.a.credentialsId
209              String spec = Ctx.creds[id]
210              if (spec == null) throw new StepFailure("Could not find credentials entry with ID '${id}'")
211              def p = spec.split('\\|', -1) as List
212              if (b.kind == 'up') { set(old, b.a.usernameVariable, p[1]); set(old, b.a.passwordVariable, p[2]); added << p[2] }
213              else if (b.kind == 'str') { set(old, b.a.variable, p[1]); added << p[1] }
214              else { File f = File.createTempFile('secret', '', Ctx.ws); f.text = p[1]; tmp << f; set(old, b.a.variable, f.path); added << p[1] }
215          }
216          Ctx.secrets.addAll(added)
217          try { c() } finally { old.each { k, v -> if (v == null) Ctx.env.remove(k) else Ctx.env[k] = v }; tmp*.delete() }
218      }
219      private void set(Map old, String k, String v) { old[k] = Ctx.env[k]; Ctx.env[k] = v }
220      def methodMissing(String n, Object args) {
221          def r = Ctx.libCall(n, args, this)
222          if (!r.is(Ctx.NOLIB)) return r
223          throw new StepFailure("java.lang.NoSuchMethodError: No such DSL method '${n}' found among steps [archiveArtifacts, dir, echo, error, fileExists, input, junit, pwd, readFile, retry, script, sh, sleep, stash, string, timeout, timestamps, unstable, unstash, usernamePassword, withCredentials, withEnv, writeFile, file]")
224      }
225  }
226
227  // ---------- the declarative model ----------
228  class Section { Map<String, Object> m = [:]; def methodMissing(String n, Object a) { m[n] = a; return null } }
229
230  class Collector {                      // collects the closures of one block, keyed by directive name
231      Map<String, List> d = [:]
232      List<List> calls = []              // every call in order, so two branch lines in one anyOf both count
233      def propertyMissing(String n) { null }
234      def methodMissing(String n, Object args) { d[n] = args as List; calls << [n, args as List]; null }
235  }
236
237  class Runner {
238      Map model = [:]
239      String prefix = ''
240      boolean aborted = false
241      static Collector collect(Closure c) { Collector k = new Collector(); c.resolveStrategy = Closure.DELEGATE_FIRST; c.delegate = k; c(); k }
242
243      void runPipeline(Closure body) {
244          Collector top = collect(body)
245          Map envVars = [:]
246          // parameters
247          if (top.d['parameters']) {
248              def pk = new ParamCollector(); Closure pc = top.d['parameters'][0]; pc.resolveStrategy = Closure.DELEGATE_FIRST; pc.delegate = pk; pc()
249              pk.list.each { p -> Ctx.params[p.name] = Ctx.opts.params.containsKey(p.name) ? conv(p, Ctx.opts.params[p.name]) : p.defaultValue; Ctx.env[p.name] = Ctx.params[p.name].toString() }
250          }
251          Steps s = new Steps()
252          s.marker('Start of Pipeline') // real logs say this first
253          applyEnv(top.d['environment'], s)
254          // options
255          List<Map> optList = []
256          if (top.d['options']) { def oc = new OptCollector(); Closure l = top.d['options'][0]; l.resolveStrategy = Closure.DELEGATE_FIRST; l.delegate = oc; l(); optList = oc.list }
257          if (top.d['tools']) s.out('[minirunner] tools block ignored: nothing is installed or put on PATH by this stand-in, the machine PATH is used')
258          if (top.d['triggers']) s.out('[minirunner] triggers block ignored: this stand-in has no scheduler, a build is started by hand')
259          String agentDesc = describeAgent(top.d['agent'])
260          s.marker('node'); s.out("Running on ${agentDesc} in ${Ctx.ws}")
261          s.marker('{')
262          boolean failed = false
263          try {
264              Closure inner = {
265                  def stages = new StagesCollector(); Closure sc = top.d['stages'][0]; sc.resolveStrategy = Closure.DELEGATE_FIRST; sc.delegate = stages; sc()
266                  stages.list.each { st -> if (!failed) { try { runStage(st, s, false) } catch (Throwable e) { failed = true; failure(e, s) } } else { skip(st.name, 'earlier failure(s)', s) } }
267              }
268              wrapOptions(optList, s, inner)
269          } catch (Abort e) { Ctx.result = 'ABORTED'; if (!e.reported) s.out('Aborted: ' + e.message) }
270          catch (Throwable e) { failure(e, s) }
271          // post
272          if (System.getenv("MINIRUNNER_DEBUG")) println "debug post=" + top.d["post"]
273          if (top.d["post"]) runPost(top.d['post'][0], s, 'Declarative: Post Actions')
274          s.marker('}'); s.marker('// node'); s.marker('End of Pipeline')
275          Ctx.log('', 'Finished: ' + Ctx.result)
276      }
277      def conv(Map p, String v) { p.type == 'bool' ? v.toBoolean() : v }
278      void failure(Throwable e, Steps s) {
279          if (e instanceof Abort) { Ctx.result = 'ABORTED'; if (!e.reported) s.out('Aborted: ' + e.message); return }
280          if (!(e instanceof StepFailure && e.reported)) s.out('ERROR: ' + e.message)
281          Ctx.result = 'FAILURE'
282          if (System.getenv('MINIRUNNER_DEBUG')) e.printStackTrace()
283      }
284      String describeAgent(List a) {
285          if (a == null) return 'stand-in-agent'
286          def x = a[0]
287          if (x instanceof Closure) { def k = collect(x); if (k.d.label) return "stand-in-agent (label ${k.d.label[0]})"; if (k.d.docker) return "stand-in-agent ([minirunner] image ${k.d.docker[0] instanceof Map ? k.d.docker[0].image : k.d.docker[0]} is NOT started, host shell used)"; return 'stand-in-agent' }
288          return 'stand-in-agent'
289      }
290      void applyEnv(List ec, Steps s) {
291          if (!ec) return
292          def eb = new EnvBuilder(); ec[0].resolveStrategy = Closure.DELEGATE_FIRST; ec[0].delegate = eb; ec[0]()
293      }
294      void wrapOptions(List<Map> opts, Steps s, Closure inner) {
295          Closure c = inner
296          opts.reverse().each { o ->
297              Closure prev = c
298              if (o.name == 'timeout') c = { s.timeout(o.args) { prev() } }
299              else if (o.name == 'retry') c = { s.retry(o.args) { prev() } }
300              else if (o.name == 'timestamps') c = { s.timestamps { prev() } }
301          }
302          c()
303      }
304      void skip(String name, String why, Steps s) {
305          s.marker('stage'); s.marker("{ (${name})"); s.out("Stage \"${name}\" skipped due to ${why}"); s.marker('}'); s.marker('// stage')
306      }
307      void runStage(Map st, Steps parent, boolean quiet) {
308          Steps s = parent
309          if (st.when && !evalWhen(st.when[0], s)) { skip(st.name, 'when conditional', s); return }
310          s.marker('stage'); s.marker("{ (${st.name})")
311          Map saved = new HashMap(Ctx.env)
312          Throwable err = null
313          try {
314              if (st.environment) applyEnv(st.environment, s)
315              if (st.input) { def k = collect(st.input[0]); s.input([message: k.d.message[0]]) }
316              Closure body = {
317                  if (st.steps) { Closure sc = st.steps[0]; sc.resolveStrategy = Closure.DELEGATE_FIRST; sc.delegate = s; sc() }
318                  else if (st.parallel) runParallel(st.parallel[0], s)
319                  else if (st.stages) { def stages = new StagesCollector(); st.stages[0].resolveStrategy = Closure.DELEGATE_FIRST; st.stages[0].delegate = stages; st.stages[0](); stages.list.each { runStage(it, s, false) } }
320              }
321              List<Map> optList = []
322              if (st.options) { def oc = new OptCollector(); st.options[0].resolveStrategy = Closure.DELEGATE_FIRST; st.options[0].delegate = oc; st.options[0](); optList = oc.list }
323              wrapOptions(optList, s, body)
324          } catch (Throwable e) { err = e; failure(e, s) }
325          if (st.post) runPost(st.post[0], s, null)
326          Ctx.env.clear(); Ctx.env.putAll(saved)
327          s.marker('}'); s.marker('// stage')
328          if (err != null) { if (err instanceof Abort) { err.reported = true; throw err }; def f = new StepFailure(err.message); f.reported = true; throw f }
329      }
330      void runParallel(Closure pc, Steps s) {
331          def stages = new StagesCollector(); pc.resolveStrategy = Closure.DELEGATE_FIRST; pc.delegate = stages; pc()
332          s.marker('parallel')
333          List<Throwable> errs = Collections.synchronizedList([])
334          def threads = stages.list.collect { st ->
335              Thread.start {
336                  Steps bs = new Steps("[${st.name}] ")
337                  try { runStage(st, bs, false) } catch (Throwable e) { errs << e; Ctx.log(bs.prefix, 'ERROR: ' + e.message) }
338              }
339          }
340          threads*.join()
341          if (errs) throw new StepFailure(errs[0].message)
342      }
343      boolean evalWhen(Closure wc, Steps s) {
344          Collector k = collect(wc); boolean ok = true
345          k.calls.each { c -> ok = ok && cond(c[0], c[1], s) }
346          return ok
347      }
348      boolean cond(String n, List a, Steps s) {
349          switch (n) {
350              case 'branch': return (Ctx.env.BRANCH_NAME ?: '') ==~ a[0].toString().replace('*', '.*')
351              case 'environment': return Ctx.env[a[0].name] == a[0].value
352              case 'expression': Closure c = a[0]; c.resolveStrategy = Closure.DELEGATE_FIRST; c.delegate = s; return c() as boolean
353              case 'not': return !evalWhen(a[0], s)
354              case 'allOf': { Collector k = collect(a[0]); return k.calls.every { c -> cond(c[0], c[1], s) } }
355              case 'anyOf': { Collector k = collect(a[0]); return k.calls.any { c -> cond(c[0], c[1], s) } }
356              case 'beforeAgent': case 'beforeInput': case 'beforeOptions': return true
357              default: throw new StepFailure("unknown when condition ${n}")
358          }
359      }
360      void runPost(Object postClosure, Steps s, String stageName) {
361          Closure pc = postClosure
362          if (stageName) { s.marker('stage'); s.marker("{ (${stageName})") }
363          Collector k = collect(pc)
364          String prev = Ctx.jobDir.toPath().resolve('lastResult').toFile().exists() ? new File(Ctx.jobDir, 'lastResult').text.trim() : null
365          String r = Ctx.result
366          boolean first = prev == null
367          Map<String, Boolean> hit = [
368              always: true, changed: prev != null && prev != r, fixed: prev in ['FAILURE', 'UNSTABLE'] && r == 'SUCCESS',
369              regression: prev == 'SUCCESS' && r != 'SUCCESS' ? true : false,
370              aborted: r == 'ABORTED', failure: r == 'FAILURE', success: r == 'SUCCESS', unstable: r == 'UNSTABLE',
371              unsuccessful: r != 'SUCCESS']
372          ['always', 'changed', 'fixed', 'regression', 'aborted', 'failure', 'success', 'unstable', 'unsuccessful', 'cleanup'].each { n ->
373              if (k.d.containsKey(n) && (n == 'cleanup' || hit[n])) {
374                  Closure b = k.d[n][0]; b.resolveStrategy = Closure.DELEGATE_FIRST; b.delegate = s
375                  try { b() } catch (Throwable e) { if (System.getenv("MINIRUNNER_DEBUG")) e.printStackTrace(); s.out('ERROR: ' + e.message); if (Ctx.result == 'SUCCESS') Ctx.result = 'FAILURE' }
376              }
377          }
378          if (stageName) { s.marker('}'); s.marker('// stage') }
379      }
380  }
381  class ParamCollector { List<Map> list = []
382      def string(Map a) { list << [name: a.name, defaultValue: a.defaultValue ?: '', type: 'str'] }
383      def booleanParam(Map a) { list << [name: a.name, defaultValue: a.defaultValue ?: false, type: 'bool'] }
384      def choice(Map a) { list << [name: a.name, defaultValue: a.choices[0], type: 'str'] }
385      def text(Map a) { string(a) }
386      def password(Map a) { string(a) } }
387  class OptCollector { List<Map> list = []
388      def timeout(Map a) { list << [name: 'timeout', args: a] }
389      def retry(int n) { list << [name: 'retry', args: n] }
390      def timestamps() { list << [name: 'timestamps'] }
391      def disableConcurrentBuilds() { }
392      def skipDefaultCheckout() { }
393      def skipStagesAfterUnstable() { }
394      def buildDiscarder(Object o) { }
395      def logRotator(Map m) { m }
396      def ansiColor(String s) { }
397  }
398  class StagesCollector { List<Map> list = []
399      def stage(String name, Closure c) {
400          Collector k = Runner.collect(c); Map m = [name: name]
401          k.d.each { n, a -> m[n] = a }
402          list << m
403      }
404  }
405  class EnvBuilder {
406      def propertyMissing(String n) { Ctx.env[n] }
407      def propertyMissing(String n, Object v) {
408          if (v instanceof CredResult) {
409              def p = v.spec.split('\\|', -1) as List
410              if (p[0] == 'usernamePassword') { Ctx.secrets << p[2]; Ctx.env[n + '_USR'] = p[1]; Ctx.env[n + '_PSW'] = p[2]; Ctx.env[n] = p[1] + ':' + p[2] }
411              else if (p[0] == 'file') { File f = File.createTempFile('secret', '', Ctx.ws); f.text = p[1]; Ctx.secrets << p[1]; Ctx.env[n] = f.path }
412              else { Ctx.secrets << p[1]; Ctx.env[n] = p[1] }
413          } else Ctx.env[n] = v.toString()
414      }
415      def getProperty(String n) { if (n == 'env') return new EnvProxy(); Ctx.env[n] }
416      def credentials(String id) {
417          String spec = Ctx.creds[id]
418          if (spec == null) throw new StepFailure("Could not find credentials entry with ID '${id}'")
419          return new CredResult(spec: spec)
420      }
421  }
422  class CredResult { String spec }
423
424  // ---------- the base class of a Jenkinsfile (scripted style and the pipeline entry) ----------
425  abstract class JenkinsfileBase extends Script {
426      Steps steps = new Steps()
427      def pipeline(Closure c) { new Runner().runPipeline(c) }
428      def node(Object... a) {
429          Closure c = a.last(); steps.marker('node'); steps.out("Running on stand-in-agent in ${Ctx.ws}"); steps.marker('{')
430          steps.with { c.resolveStrategy = Closure.DELEGATE_FIRST; c.delegate = steps }
431          try { c() } finally { steps.marker('}'); steps.marker('// node') }
432      }
433      def stage(String name, Closure c) {
434          steps.marker('stage'); steps.marker("{ (${name})")
435          c.resolveStrategy = Closure.DELEGATE_FIRST; c.delegate = steps
436          try { c() } finally { steps.marker('}'); steps.marker('// stage') }
437      }
438      def methodMissing(String n, Object args) { steps.invokeMethod(n, args) }
439      def propertyMissing(String n) { steps.getProperty(n) }
440  }
441
442  // ---------- main ----------
443  Map opts = [job: 'minirunner-job', params: [:], input: 'approve']
444  String file = null
445  String credFile = null
446  List argv = args as List
447  for (int i = 0; i < argv.size(); i++) {
448      switch (argv[i]) {
449          case '--job': opts.job = argv[++i]; break
450          case '--workspace': opts.workspace = argv[++i]; break
451          case '--param': def kv = argv[++i].split('=', 2); opts.params[kv[0]] = kv[1]; break
452          case '--creds': credFile = argv[++i]; break
453          case '--input': opts.input = argv[++i]; break
454          case '--branch': opts.branch = argv[++i]; break
455          case '--lib': Ctx.lib = new File(argv[++i]); break
456          case '--timestamps': Ctx.timestamps = true; break
457          default: file = argv[i]
458      }
459  }
460  Ctx.opts = opts
461  Ctx.jobDir = new File(System.getProperty('java.io.tmpdir'), "minirunner-home/jobs/${opts.job}")
462  Ctx.ws = new File(opts.workspace ?: "${Ctx.jobDir}/workspace")
463  Ctx.ws.mkdirs(); Ctx.jobDir.mkdirs()
464  File counter = new File(Ctx.jobDir, 'nextBuildNumber')
465  int number = counter.exists() ? counter.text.trim() as int : 1
466  counter.text = (number + 1).toString()
467  if (credFile) new File(credFile).eachLine { l -> if (l.trim() && !l.startsWith('#')) { def p = l.split('=', 2); Ctx.creds[p[0]] = p[1] } }
468  Ctx.env.putAll(System.getenv())
469  Ctx.env << [JOB_NAME: opts.job, BUILD_NUMBER: number.toString(), BUILD_ID: number.toString(), WORKSPACE: Ctx.ws.path,
470              BUILD_TAG: "minirunner-${opts.job}-${number}".toString(), NODE_NAME: 'stand-in-agent', JENKINS_URL: 'http://jenkins.example.com/']
471  if (opts.branch) Ctx.env.BRANCH_NAME = opts.branch
472  println "[minirunner] STAND-IN, not Jenkins. job=${opts.job} build=#${number} workspace=${Ctx.ws}"
473  println "Started by minirunner"
474  def cfg = new org.codehaus.groovy.control.CompilerConfiguration()
475  cfg.scriptBaseClass = 'JenkinsfileBase'
476  def shell = new GroovyShell(this.class.classLoader, new Binding(), cfg)
477  Script s
478  try { s = shell.parse(new File(file).text.replaceAll(/(?m)^@Library.*$/, '// @Library line: handled by --lib in this runner'), new File(file).name) } catch (Throwable e) { println "ERROR: groovy compile failed: " + e.message; System.exit(2) }
479  try { s.run() } catch (Throwable e) { if (System.getenv("MINIRUNNER_DEBUG")) e.printStackTrace(); Ctx.result = 'FAILURE'; println "ERROR: ${e.message}"; println 'Finished: FAILURE' }
480  new File(Ctx.jobDir, 'lastResult').text = Ctx.result
481  System.exit(Ctx.result == 'SUCCESS' ? 0 : 1)
```

**What each block does:**

- Lines 1 to 9: the header says what the program is and is not, and explains the two prefixes. Line 9 lists the options: `--lib DIR` (a library folder with `vars`), `--job NAME`, `--workspace DIR`, `--param K=V` (a parameter value), `--creds FILE` (made-up credentials), `--input approve|abort` (the answer to an `input`), `--branch NAME` (sets `BRANCH_NAME`) and `--timestamps`.
- Lines 10 to 14: imports, and two exception classes: `Abort` (the build is stopped: a timeout or a refused `input`, result ABORTED) and `StepFailure` (a step failed, result FAILURE). The `reported` flag stops the same message from being printed twice as the exception travels up through nested stages.
- Lines 16 to 57, class `Ctx`: the **shared state** of one build, kept in static fields: options, environment variables (a thread-safe map, because parallel branches share it), parameters, the set of secret strings, the credentials read from the file, the workspace, the result (starts as `SUCCESS`), the stashes. `libCall` (lines 28 to 37) loads `vars/NAME.groovy` from the library folder, prints the `[minirunner] global variable ... loaded from` note and calls its `call` method. `glob` (39 to 48) turns patterns like `dist/*.tar.gz` into file lists. `log` (50 to 56) is the **only place that prints**: it replaces every secret string with `****` (line 52, a plain text replacement: exactly the "masking is by exact text" limit that [section 8](15%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them) measured), adds a time when `--timestamps` is on, and flushes.
- Lines 59 to 77: `EnvProxy` and `BuildProxy` make `env.NAME`, `env.NAME = 'x'`, `currentBuild.result` and `currentBuild.currentResult` work.
- Lines 79 to 225, class `Steps`: **the steps**. Each method is one step. `echo`, `error`, `unstable`, `sleep`, `pwd`, `fileExists`, `readFile`, `writeFile` (97 to 104) are one-liners; `unstable` marks the result UNSTABLE only if it is still SUCCESS. `sh` (105 to 135) is the important one: it writes the script to a temporary file in `workspace@tmp`, runs `sh -xe file` in the current folder with the build's environment (lines 108 to 115), copies its output into the log in a thread (117 to 121), enforces the `timeout` deadline by killing the process and its children (125 to 129), and returns the exit code, the text, or throws `script returned exit code N` (131 to 134). `-x` is what produces the `+ command` lines, `-e` is what stops at the first failure. Lines 118 to 120 catch the error that appears when a timeout kills the process and its output pipe closes: **this was a bug in the first version**, which printed a long Java stack trace when a timeout fired; the fix is the `try ... catch (IOException e)` there. `bat` (136) refuses: the runner only has `sh`. `dir`, `withEnv`, `script`, `timestamps`, `timeout` (137 to 150) set a folder, set variables, run Groovy, switch timestamps on, and set a deadline for the nested steps. `retry` (151 to 160) is the loop of [section 9](15%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures) point 6: it prints the error, prints `Retrying`, and runs again until the count is used. `input` (161 to 168) does **not wait** for a person: it prints a `[minirunner]` note and answers with `--input`. `archiveArtifacts`, `stash`, `unstash`, `junit` (169 to 200) copy files and count test results; the "No artifacts found" error of [section 9](15%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures) is line 175, and `junit` reads the XML with a real XML parser and marks the build UNSTABLE when tests failed. Lines 201 to 219: the credential bindings (`usernamePassword`, `string`, `file`) and `withCredentials`, which looks the id up in the credentials file, binds variables, adds the secret values to the masking set, and **restores the old variables at the end of the block**. Lines 220 to 224: `methodMissing`: any step that is not defined here is first looked up as a library step; if there is none, the "No such DSL method" error of [section 9](15%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures) point 4 is thrown.
- Lines 227 to 235: `Section` and `Collector`. A declarative Jenkinsfile is a nest of method calls with closures (`stage('x') { steps { ... } }`). The runner runs each block with a `Collector` as its delegate, which **records** every call it receives (`d[n]` the closure by name; `calls` every call in order, so two `branch` lines in one `anyOf` both count) instead of executing it. This is how the runner reads the structure before it runs anything.
- Lines 237 to 276, `Runner.runPipeline`: the **order of a declarative run**. Collect the top-level directives; read the parameters and set `params` and the environment (247 to 250); print `Start of Pipeline`; apply `environment`; read `options`; print the notes that `tools` and `triggers` are ignored (257 and 258); print the node line (259 and 260); then run the stages inside the `options` wrappers (263 to 270). **Line 266** is the rule "after a failure the later stages are skipped": once `failed` is true, every other stage only prints its skip line. Line 273 runs the pipeline's `post`; line 275 prints `Finished: RESULT`.
- Lines 277 to 306: `conv` (a boolean parameter is converted), `failure` (prints the `ERROR:` line once and sets FAILURE, or ABORTED for `Abort`), `describeAgent` (the text after `Running on`: a Docker agent is **not started**, the note says so), `applyEnv`, `wrapOptions` (wraps the stages in `timeout`, `retry` and `timestamps`, innermost last) and `skip`, which prints the `Stage "X" skipped due to ...` line.
- Lines 307 to 329, `runStage`: evaluates `when` first (skip if false, line 309); prints the stage markers; saves and later restores the environment so a stage's `environment` does not leak (311 and 326); runs the stage's `input`, then its `steps`, `parallel` or nested `stages`; runs the stage's `post`; and rethrows a failure so the pipeline knows (328).
- Lines 330 to 342, `runParallel`: one Java **thread** per branch, each with a `[Name] ` prefix on its lines; all threads are joined; if any failed, the stage fails. There is no `failFast`: the other branches always run to the end. Because threads print as they go, **the order of lines between branches changes from run to run**, which is why the outputs of [section 7](15%20the%20jenkinsfile_3.md#7-when-parallel-and-input) are only compared by content.
- Lines 343 to 359, `evalWhen` and `cond`: the `when` conditions: `branch` (a pattern where `*` matches anything, compared with `BRANCH_NAME`), `environment`, `expression` (runs the closure and reads it as true or false), `not`, `allOf`, `anyOf`; `beforeAgent`, `beforeInput` and `beforeOptions` are accepted and have no effect. Any other condition throws an error.
- Lines 360 to 379, `runPost`: reads the **previous build's result** from the file `lastResult` (line 364), works out which conditions are true (367 to 371: for example `fixed` means "the previous result was FAILURE or UNSTABLE and now it is SUCCESS"), and then walks the ten conditions **in the documented order** (line 372), running each block that exists and is true, with `cleanup` always last. An error inside a `post` block is printed and turns a SUCCESS into a FAILURE (line 375).
- Lines 381 to 422: small collectors for `parameters` (a `choice` takes its first item as the default), `options` (`timeout`, `retry` and `timestamps` act; the others are accepted and ignored), `stages` (turns each `stage('Name') { ... }` into a map), and `environment` (line 405 on: `credentials('id')` returns a record; assigning it to a name `REG` creates `REG`, `REG_USR` and `REG_PSW` for a username-and-password entry, and adds the secret to the masking set).
- Lines 425 to 440: `JenkinsfileBase`, the base class every Jenkinsfile is parsed with: `pipeline { }` starts a `Runner`; `node` and `stage` give the **scripted** style (part 1) a log with the same markers; any other call goes to `Steps`.
- Lines 442 to 481: `main`. It reads the options (447 to 459); makes the job folder under the system temp directory (`minirunner-home/jobs/NAME`, line 461); reads and increments the build number in `nextBuildNumber` (464 to 466); reads the made-up credentials file (467); fills the environment: the machine's variables plus `JOB_NAME`, `BUILD_NUMBER`, `BUILD_ID`, `WORKSPACE`, `BUILD_TAG`, `NODE_NAME`, `JENKINS_URL` (468 to 470; the URL is an example name), and `BRANCH_NAME` if given (471); prints the first two lines of every log (472 and 473); parses the Jenkinsfile with the `@Library` line **replaced by a comment** (line 478, so the version after `@` is ignored); runs it (479); writes `lastResult` for the next build's `post` (480); and exits with 0 only if the result is SUCCESS (481).

**5. What the runner changes about reality, and what the last point means.** Four differences matter for interviews. First, a real Jenkins runs a Jenkinsfile through a special engine that can **pause and resume** a pipeline and runs it inside a **sandbox** that blocks risky Groovy; the runner does neither, so a Jenkinsfile that works here may be refused by a real sandbox. Second, a real Jenkins has a **queue and agents**, so one build can wait for hours; here the build starts at once. Third, the **wording** of messages (`Stage "Deploy" skipped due to earlier failure(s)`, `No such DSL method`, `Could not find credentials entry with ID`) is the stand-in's imitation; the Jenkins documentation and public bug reports use similar words, but the exact text on a given version was not checked. Fourth, `input` does not wait. Everything that the runner **executes for real** (the shell commands and their exit codes, the environment, string quoting in Groovy, the order of `post` blocks as the documentation lists them) is evidence about the commands; everything about **Jenkins itself** is only as good as the documentation page quoted in [section 12](#12-how-the-output-in-this-doc-was-actually-captured).

**6. `jenkinsfile_lint.py`: the checker, in full.** It has 273 lines. This is `minirunner/jenkinsfile_lint.py`:

```
  1  #!/usr/bin/env python3
  2  """jenkinsfile_lint.py: a small structural checker for DECLARATIVE Jenkinsfiles (a stand-in, not Jenkins).
  3
  4  It reads the file as text (no Groovy is run) and checks the shape of the declarative grammar documented at
  5  https://www.jenkins.io/doc/book/pipeline/syntax/ :
  6    1  brackets and quotes are balanced
  7    2  exactly one top-level pipeline { } block (an optional @Library line may come first)
  8    3  pipeline has an agent and a stages block; stages is not empty
  9    4  only known sections and directives appear where they appear (for example no 'steps' directly under pipeline)
 10    5  every stage has a unique, non-empty name and exactly one of steps / stages / parallel / matrix
 11    6  steps blocks are not empty and contain no stage; parallel contains only stages
 12    7  post conditions, when conditions, options and triggers use names from the documented lists
 13    8  warning: a double-quoted sh/echo string that interpolates a variable bound from a credential (Groovy interpolation of a secret)
 14  It does NOT check that a step exists, that plugins are installed, Groovy semantics, or the sandbox.
 15  usage: jenkinsfile_lint.py FILE [FILE ...]      exit code 0 = no errors (warnings allowed), 1 = errors
 16  """
 17  import re, sys
 18
 19  PIPELINE_CHILDREN = {"agent", "environment", "options", "parameters", "triggers", "tools", "stages", "post", "libraries"}
 20  STAGE_CHILDREN = {"agent", "environment", "options", "input", "when", "tools", "post", "steps", "stages", "parallel", "matrix", "failFast"}
 21  BODIES = {"steps", "stages", "parallel", "matrix"}
 22  POST_CONDS = {"always", "changed", "fixed", "regression", "aborted", "failure", "success", "unstable", "unsuccessful", "cleanup"}
 23  WHEN_CONDS = {"branch", "buildingTag", "changelog", "changeset", "changeRequest", "environment", "equals", "expression", "tag",
 24                "not", "allOf", "anyOf", "triggeredBy", "beforeAgent", "beforeInput", "beforeOptions"}
 25  OPTIONS = {"buildDiscarder", "checkoutToSubdirectory", "disableConcurrentBuilds", "disableResume", "newContainerPerStage", "overrideIndexTriggers",
 26             "preserveStashes", "quietPeriod", "retry", "skipDefaultCheckout", "skipStagesAfterUnstable", "timeout", "timestamps",
 27             "parallelsAlwaysFailFast", "ansiColor", "lock"}
 28  TRIGGERS = {"cron", "pollSCM", "upstream", "githubPush", "gitlab"}
 29  PARAMS = {"string", "text", "booleanParam", "choice", "password", "file"}
 30  AGENT_KEYS = {"label", "docker", "dockerfile", "node", "kubernetes", "customWorkspace", "any", "none"}
 31  INPUT_KEYS = {"message", "id", "ok", "submitter", "submitterParameter", "parameters"}
 32
 33
 34  def tokenize(src):
 35      """tokens: (kind, text, line). kinds: word, str, sym. comments are dropped."""
 36      toks, i, line, n = [], 0, 1, len(src)
 37      while i < n:
 38          c = src[i]
 39          if c == "\n":
 40              line += 1; i += 1; continue
 41          if c in " \t\r":
 42              i += 1; continue
 43          if src.startswith("//", i):
 44              while i < n and src[i] != "\n": i += 1
 45              continue
 46          if src.startswith("/*", i):
 47              j = src.find("*/", i + 2)
 48              if j < 0: raise ValueError(f"line {line}: comment is never closed")
 49              line += src.count("\n", i, j); i = j + 2; continue
 50          if src.startswith("'''", i) or src.startswith('"""', i):
 51              q = src[i:i + 3]; j = src.find(q, i + 3)
 52              if j < 0: raise ValueError(f"line {line}: triple-quoted string is never closed")
 53              toks.append(("str", src[i:j + 3], line)); line += src.count("\n", i, j); i = j + 3; continue
 54          if c in "'\"":
 55              j = i + 1
 56              while j < n and src[j] != c:
 57                  if src[j] == "\\": j += 1
 58                  if j < n and src[j] == "\n": raise ValueError(f"line {line}: string is not closed on the same line")
 59                  j += 1
 60              if j >= n: raise ValueError(f"line {line}: string is never closed")
 61              toks.append(("str", src[i:j + 1], line)); i = j + 1; continue
 62          m = re.match(r"[A-Za-z_@$][\w.$]*", src[i:])
 63          if m:
 64              toks.append(("word", m.group(0), line)); i += len(m.group(0)); continue
 65          toks.append(("sym", c, line)); i += 1
 66      return toks
 67
 68
 69  class Node:
 70      def __init__(self, name, args, line):
 71          self.name, self.args, self.line, self.children = name, args, line, None  # children None = no block
 72
 73      def kids(self, *names):
 74          return [k for k in (self.children or []) if k.name in names]
 75
 76
 77  def parse(toks, i, closing, open_line=0):
 78      """parse statements until the closing brace. returns (nodes, next index)."""
 79      nodes = []
 80      while i < len(toks):
 81          kind, text, line = toks[i]
 82          if kind == "sym" and text == "}":
 83              if not closing: raise ValueError(f"line {line}: unexpected }}")
 84              return nodes, i + 1
 85          if kind == "sym" and text in ";,": i += 1; continue
 86          # a statement: head word then argument tokens up to a '{' or the end of the line
 87          head_line = line
 88          name = text if kind == "word" else "<expr>"
 89          j = i + 1; depth = 0; args = []
 90          while j < len(toks):
 91              k2, t2, l2 = toks[j]
 92              if depth == 0 and l2 != toks[j - 1][2] and not (k2 == "sym" and t2 in "{.)"):
 93                  break
 94              if k2 == "sym" and t2 in "([": depth += 1
 95              if k2 == "sym" and t2 in ")]": depth -= 1
 96              if k2 == "sym" and t2 == "{" and depth == 0: break
 97              if k2 == "sym" and t2 == "}" and depth == 0: break
 98              args.append(t2); j += 1
 99          node = Node(name, " ".join(args), head_line)
100          if j < len(toks) and toks[j][0] == "sym" and toks[j][1] == "{":
101              node.children, j = parse(toks, j + 1, True, toks[j][2])
102              # chained blocks on the same line:  a { } b { }  is one Groovy expression, not two directives
103              if j < len(toks) and toks[j][0] == "word" and toks[j][2] == toks[j - 1][2]:
104                  node.chained = True
105          nodes.append(node)
106          i = j
107      if closing: raise ValueError(f"line {open_line}: the {{ opened here is never closed (reached the end of the file)")
108      return nodes, i
109
110
111  def stage_name(node):
112      m = re.match(r"\(?\s*(['\"])(.*?)\1", node.args)
113      return m.group(2) if m else None
114
115
116  class Lint:
117      def __init__(self, path, src):
118          self.path, self.src = path, src
119          self.errors, self.warnings = [], []
120          self.stage_names = set()
121          self.cred_vars = set()
122
123      def err(self, line, msg): self.errors.append((line, msg))
124      def warn(self, line, msg): self.warnings.append((line, msg))
125
126      def run(self):
127          try:
128              toks = tokenize(self.src)
129              if not toks: self.err(1, "the file is empty"); return self
130              nodes, _ = parse(toks, 0, False)
131          except ValueError as e:
132              m = re.match(r"line (\d+): (.*)", str(e))
133              self.err(int(m.group(1)) if m else 0, m.group(2) if m else str(e)); return self
134          pipes = [n for n in nodes if n.name == "pipeline" and n.children is not None]
135          if not pipes:
136              if any(n.name in ("node", "stage") for n in nodes): self.warn(1, "no pipeline { } block: this looks like a SCRIPTED pipeline, which this linter does not check")
137              else: self.err(1, "no top-level pipeline { } block found")
138              return self
139          if len(pipes) > 1: self.err(pipes[1].line, "more than one pipeline { } block")
140          for n in nodes:
141              if n is not pipes[0] and not n.name.startswith("@") and n.name not in ("def", "import", "<expr>"):
142                  self.err(n.line, f"'{n.name}' outside the pipeline block: declarative syntax allows only pipeline {{ }} at the top")
143          self.pipeline(pipes[0])
144          return self
145
146      def pipeline(self, p):
147          seen = set()
148          for k in p.children:
149              if k.name not in PIPELINE_CHILDREN:
150                  hint = " (steps belong inside a stage)" if k.name in ("steps", "stage", "sh", "echo") else ""
151                  self.err(k.line, f"'{k.name}' is not allowed directly under pipeline{hint}")
152                  continue
153              if k.name in seen: self.err(k.line, f"'{k.name}' appears twice under pipeline")
154              seen.add(k.name)
155              if getattr(k, "chained", False): self.err(k.line, f"two blocks on one line after '{k.name}': Groovy reads them as one expression, put each on its own line")
156          if "agent" not in seen: self.err(p.line, "pipeline has no agent (use agent any, or agent none and an agent in each stage)")
157          if "stages" not in seen: self.err(p.line, "pipeline has no stages block")
158          for k in p.children:
159              f = getattr(self, "d_" + k.name, None)
160              if f: f(k)
161
162      # --- directives ---
163      def d_agent(self, k):
164          if k.children is None:
165              if k.args.strip() not in ("any", "none"): self.err(k.line, f"agent needs any, none or a block, found '{k.args.strip()}'")
166              return
167          keys = [c.name for c in k.children]
168          if not keys: self.err(k.line, "empty agent block")
169          for c in k.children:
170              if c.name not in AGENT_KEYS: self.err(c.line, f"unknown agent option '{c.name}'")
171
172      def d_environment(self, k):
173          for c in k.children or []:
174              m = re.match(r"=\s*credentials\s*\(", c.args)
175              if m: self.cred_vars.add(c.name)
176
177      def d_options(self, k):
178          for c in k.children or []:
179              if c.name not in OPTIONS: self.err(c.line, f"unknown option '{c.name}'")
180
181      def d_parameters(self, k):
182          for c in k.children or []:
183              if c.name not in PARAMS: self.err(c.line, f"unknown parameter type '{c.name}'")
184
185      def d_triggers(self, k):
186          for c in k.children or []:
187              if c.name not in TRIGGERS: self.err(c.line, f"unknown trigger '{c.name}'")
188
189      def d_tools(self, k): pass
190
191      def d_post(self, k):
192          if not k.children: self.err(k.line, "empty post block")
193          for c in k.children or []:
194              if c.name not in POST_CONDS: self.err(c.line, f"'{c.name}' is not a post condition (allowed: {', '.join(sorted(POST_CONDS))})")
195              elif c.children is None: self.err(c.line, f"post condition '{c.name}' needs a block")
196              else: self.body(c)
197              if getattr(c, "chained", False): self.err(c.line, f"two blocks on one line after '{c.name}': Groovy reads them as one expression, put each on its own line")
198
199      def d_stages(self, k):
200          names = set()
201          stages = k.kids("stage")
202          if not stages: self.err(k.line, "stages block has no stage")
203          for c in k.children or []:
204              if c.name != "stage": self.err(c.line, f"only stage {{ }} may appear in stages, found '{c.name}'")
205          for s in stages: self.stage(s, names)
206
207      def stage(self, s, siblings):
208          name = stage_name(s)
209          if not name: self.err(s.line, "stage without a name (write stage('Name') { ... })")
210          elif name in siblings: self.err(s.line, f"stage name '{name}' is used twice among the same siblings")
211          else: siblings.add(name)
212          if name: self.stage_names.add(name)
213          if s.children is None: self.err(s.line, "stage has no block"); return
214          bodies = [c for c in s.children if c.name in BODIES]
215          for c in s.children:
216              if c.name not in STAGE_CHILDREN: self.err(c.line, f"'{c.name}' is not allowed inside a stage"); continue
217              if getattr(c, "chained", False): self.err(c.line, f"two blocks on one line after '{c.name}': put each on its own line")
218          label = name or "?"
219          if len(bodies) != 1: self.err(s.line, f"stage '{label}' needs exactly one of steps, stages, parallel or matrix (found {len(bodies)})")
220          for c in s.children:
221              if c.name == "steps": self.steps(c)
222              elif c.name == "stages": self.d_stages(c)
223              elif c.name == "parallel":
224                  inner = c.children or []; pn = set()
225                  if not inner: self.err(c.line, "empty parallel block")
226                  for x in inner:
227                      if x.name == "failFast": continue
228                      if x.name != "stage": self.err(x.line, f"only stage may appear in parallel, found '{x.name}'")
229                      else: self.stage(x, pn)
230              elif c.name == "post": self.d_post(c)
231              elif c.name == "when": self.when(c)
232              elif c.name == "agent": self.d_agent(c)
233              elif c.name == "environment": self.d_environment(c)
234              elif c.name == "options": self.d_options(c)
235              elif c.name == "input":
236                  for x in c.children or []:
237                      if x.name not in INPUT_KEYS: self.err(x.line, f"unknown input option '{x.name}'")
238
239      def when(self, w):
240          for c in w.children or []:
241              if c.name not in WHEN_CONDS: self.err(c.line, f"unknown when condition '{c.name}'")
242              if c.name in ("not", "allOf", "anyOf"):
243                  self.when(c)
244
245      def steps(self, st):
246          if not st.children: self.err(st.line, "steps block is empty (a stage needs at least one step)"); return
247          self.body(st)
248
249      def body(self, n):
250          """free Groovy: only look for nested stage and for secrets interpolated into double quotes."""
251          for c in n.children or []:
252              if c.name == "stage": self.err(c.line, "stage inside steps: stages cannot be nested in steps (use stages or parallel in the stage)")
253              if c.name in ("sh", "echo", "bat") and c.args.strip().startswith('"'):
254                  for v in self.cred_vars:
255                      if re.search(r"\$\{?" + re.escape(v) + r"(_USR|_PSW)?\b", c.args):
256                          self.warn(c.line, f"double-quoted {c.name} interpolates ${v} in Groovy: a secret would be copied into the command line. Use single quotes so the shell expands it")
257              if c.children is not None: self.body(c)
258
259
260  def main(paths):
261      bad = 0
262      for p in paths:
263          r = Lint(p, open(p).read()).run()
264          for line, msg in sorted(r.errors): print(f"{p}:{line}: ERROR: {msg}")
265          for line, msg in sorted(r.warnings): print(f"{p}:{line}: WARNING: {msg}")
266          print(f"{p}: {'FAILED' if r.errors else 'ok'} ({len(r.errors)} error(s), {len(r.warnings)} warning(s), {len(r.stage_names)} stage(s))")
267          bad += bool(r.errors)
268      return 1 if bad else 0
269
270
271  if __name__ == "__main__":
272      if len(sys.argv) < 2: print(__doc__); sys.exit(2)
273      sys.exit(main(sys.argv[1:]))
```

**What each block does:**

- Lines 1 to 16: the docstring: eight checks and the honest list of what is **not** checked (steps that do not exist, plugins, Groovy meaning, the sandbox). The exit code is 0 without errors and 1 with errors; warnings do not change it.
- Lines 17 to 31: the **name lists**: what may appear directly under `pipeline` (line 19), under a `stage` (20), the four bodies (21), the ten post conditions (22), the `when` conditions (23 and 24), the options (25 to 27), the triggers (28), the parameter types (29), the agent keys (30) and the `input` keys (31). These lists were typed from the Pipeline Syntax page and from common plugins (for example `githubPush` and `lock`); a real Jenkins is the authority, and a name missing from a list here would be reported as an error although Jenkins might accept it.
- Lines 34 to 66, `tokenize`: turns the text into words, strings and symbols with their line numbers. It skips whitespace and comments (43 to 49), reads triple-quoted strings (50 to 53) and single-line strings (54 to 61), and raises an error with a line number for an unclosed comment or string.
- Lines 69 to 108, `Node` and `parse`: builds a tree of statements. A statement is a head word, its arguments up to the end of the line or an opening brace, and an optional block (86 to 101). The comment on lines 102 to 104 is the one-line-blocks check: if a word follows the closing brace on the **same line**, the node is marked `chained`. Lines 82 to 84 report a stray `}`; line 107 reports the `{ opened here is never closed` of `Jenkinsfile.bad2`.
- Line 111 to 113: `stage_name` reads the quoted name from `stage('Name')`.
- Lines 116 to 144, `Lint.run`: tokenizes and parses, turning any error into a report line (127 to 133); finds the one `pipeline` block; if there is none, a file with `node` is reported as scripted (a warning, not an error); rejects anything else at the top except an `@Library` line or a `def` (140 to 142).
- Lines 146 to 160, `pipeline`: each child must be in the allowed list (149 to 152, with a hint that steps belong in a stage); no directive twice; the chained check (155); and the two required parts: `agent` (156) and `stages` (157). Then each directive is checked by the method `d_NAME` of the same name (158 to 160).
- Lines 163 to 197: the directive checks: `d_agent` (`any`, `none`, or a block of known keys), `d_environment` (remembers which names are assigned from `credentials(...)`, which feeds the warning), `d_options`, `d_parameters`, `d_triggers`, `d_post` (each name must be a post condition and have a block, and the chained check again).
- Lines 199 to 237, `d_stages` and `stage`: names are compared among **siblings** only (so the same name in two parallel branches is fine, as [section 3](15%20the%20jenkinsfile_1.md#3-pipeline-agent-stages-and-steps) found on real files); each stage needs exactly one of `steps`, `stages`, `parallel` or `matrix` (219); children must be in the allowed list (216, the source of `'sh' is not allowed inside a stage`); `parallel` may contain only stages and `failFast`; `input` keys are checked.
- Lines 239 to 257: `when` checks the condition names, going into `not`, `allOf` and `anyOf`; `steps` rejects an empty block; `body` looks inside free Groovy for two things only: a `stage` placed in `steps`, and the **warning** about a double-quoted `sh`, `echo` or `bat` that contains `$NAME` or `${NAME}` (with `_USR` or `_PSW`) of a variable assigned from `credentials(...)` (253 to 256).
- Lines 260 to 273: `main` prints `file:line: ERROR: ...` lines sorted by line, then `WARNING` lines, then a count line; it returns 1 if any file had an error.

**7. How the two are used in this doc.** The runner printed every run log of parts 2 to 4; the checker printed the three checker outputs (`lint_good`, `lint_bad`, `lint_real_world`). Both were run from `docs/15/runs/make_runs.sh` and `make_runs2.sh`, which re-create every log in the doc, so each output can be reproduced. The files shown are the ones in the folder `jenkins/minirunner/` that doc 16 uses too (the doc's copy was checked to be identical).

### Connecting back

The simple version said "a runner that runs the commands for real, a checker that reads the shape". The table separates them; the numbered line ranges are the code a reader can follow; the runner's collector (point 4) is how a Jenkinsfile that looks like a configuration is really a program; and the list in point 5 is the honest edge of what the logs prove. [section 12](#12-how-the-output-in-this-doc-was-actually-captured) gives the full ledger of what ran, what stood in and what comes from documentation.

---

## 12. How the output in this doc was actually captured

### Simple version

This section is the ledger: what was run for real, what was a stand-in, what is copied from the Jenkins documentation and not run, and what was not touched at all. The main result is the same as in doc 14: **no real Jenkins ran, so no output here is Jenkins output.**

### Real-life example

A lab report has a methods page. It says "measured with this instrument", "estimated with this formula from the manufacturer's data sheet" and "not measured". A reader who wants to repeat the work, or doubt it, goes straight to the line that matters.

### Real-world use case

An interviewer who asks "so which of this did you actually see work?" gets this page. The commands in the pipelines did run; the way Jenkins treats a Jenkinsfile is from its documentation; and the reader who has a real Jenkins knows where to compare: the log layouts of [section 9](15%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures) and the secret masking of [section 8](15%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them).

### Technical deep dive

**1. What ran for real.**

| what | where | what it proves |
|---|---|---|
| every `sh` step of the example Jenkinsfiles, through `sh -xe` on this machine | [section 3](15%20the%20jenkinsfile_1.md#3-pipeline-agent-stages-and-steps), [section 4](15%20the%20jenkinsfile_2.md#4-the-everyday-steps-sh-stash-archiveartifacts-junit-and-tools), [section 5](15%20the%20jenkinsfile_2.md#5-post-always-success-and-failure), [section 6](15%20the%20jenkinsfile_2.md#6-environment-parameters-and-options), [section 7](15%20the%20jenkinsfile_3.md#7-when-parallel-and-input), [section 8](15%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them), [section 9](15%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures) | the commands, exit codes and `+` lines are real shell behaviour |
| three real unit tests of the Accounts API's in-memory repository (`pytest`) and a real `tar` | [section 3](15%20the%20jenkinsfile_1.md#3-pipeline-agent-stages-and-steps) | the running example's test and package stage work on real code |
| the quote experiments of `j08-quotes` (single and double quotes, `;` in a value) | [section 8](15%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them) | Groovy expands double-quoted strings before the shell does, and that allows injection |
| secret masking by exact text, and the three forms that slip through | [section 8](15%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them) | masking replaces only the exact string |
| the checker on good files, bad files and two real Jenkinsfiles found on this machine | [section 2](15%20the%20jenkinsfile_1.md#2-declarative-against-scripted-pipelines), [section 3](15%20the%20jenkinsfile_1.md#3-pipeline-agent-stages-and-steps), [section 9](15%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures) | the structural rules of the declarative grammar, as typed into the checker |
| the six failing pipelines (`j09`), and the shared library run (`j10`) | [section 9](15%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures), [section 10](15%20the%20jenkinsfile_4.md#10-shared-libraries-and-multibranch-pipelines) | the failure messages of the stand-in and how a library step is called |
| the practice file's questions (python, shell, the checker) | the practice file | the readers' exercises run as written |

**2. What stood in.** All of it is code that imitates one part of Jenkins and is shown in full in [section 11](#11-the-stand-in-tools-in-full-the-runner-and-the-checker-used-for-every-output-in-this-doc).

| stand-in | stands for | difference that matters |
|---|---|---|
| `minirunner.groovy` | the Jenkins engine that runs a Jenkinsfile | no queue, agents, plugins, sandbox or restart; `input` answers by itself; `failFast`, `tools`, `triggers` and Docker agents are ignored with a note |
| `jenkinsfile_lint.py` | the declarative parser's checks | a subset of the grammar; the name lists were typed by hand |
| the credentials file of `j07-creds` | the Jenkins credentials store | plain text; the values are made up (`secret123`, `another-test-value`) |
| the made-up library folder `lib-accounts` | a library repository configured in Jenkins | no Jenkins configuration, the version after `@` is ignored |

**3. Labelled documentation samples (not run, with the source).**

| sample or fact | source |
|---|---|
| the post conditions and their order, `when` conditions and `beforeAgent`, `input` options, `failFast`, `credentials()`, `tools`, `triggers` and `options` examples, parameter types | https://www.jenkins.io/doc/book/pipeline/syntax/ (fetched) |
| the credential variables `_USR` and `_PSW`, masking only reduces accidental exposure, never put a secret in a double-quoted string, injection through parameters, the build environment variables | https://www.jenkins.io/doc/book/pipeline/jenkinsfile/ (fetched) |
| credential kinds, scopes, encrypted storage, use by id | https://www.jenkins.io/doc/book/using/using-credentials/ (fetched) |
| library layout (`src`, `vars`, `resources`), `call`, `@Library`, the trailing `_`, default version, trusted and untrusted libraries | https://www.jenkins.io/doc/book/pipeline/shared-libraries/ (fetched) |
| what a multibranch pipeline is, scanning, `BRANCH_NAME`, `CHANGE_ID`, organization folders | https://www.jenkins.io/doc/book/pipeline/multibranch/ (fetched) |
| a build stuck as "Still waiting to schedule task / Waiting for next available executor" | https://community.jenkins.io/t/still-waiting-to-schedule-task-waiting-for-next-available-executor/10493 (search excerpt only) |
| a secret passed to `sh` by Groovy string interpolation gives a warning | https://community.jenkins.io/t/pipeline-using-curl-and-issues-with-interploation-of-credentials/2269 (search excerpt only) |
| the remote trigger call (`/job/NAME/build`, API token) | https://www.jenkins.io/doc/book/using/remote-access-api/ (fetched in doc 14) |

Where a page was only seen as a search excerpt, the doc used only the sentences visible in the excerpt; only a few words of any page are quoted.

**4. What was not run at all.** A Jenkins controller or agent; a real queue; the Blue Ocean or classic web page; the sandbox and script approval; a library configured in Manage Jenkins; a multibranch scan; a real `input` that waits for a person; `failFast`; the `tools` and `triggers` blocks; a Docker agent; a real credential store; the Jenkins command-line linter; a real build of the Accounts API image or a push to a registry. The sample patterns of [section 8](15%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them) point 5 (`docker login`, `kubectl`) were not run because no registry and no cluster are reachable from here; [doc 16](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md) uses them with the shared names.

**5. Doubts, said plainly.**

- The wording of the stand-in's messages is imitation; only the **shape** of the Jenkins messages is known from documentation and public reports. Compare with your own Jenkins before quoting them.
- The order of lines of parallel branches differs from run to run (two captures of the same Jenkinsfile gave the same lines in a different order): outputs with `parallel` are only reliable by content.
- The checker's name lists may lack a directive that a plugin adds, or include one that a given Jenkins version removed.
- One shared file was changed by this doc: `minirunner.groovy` was edited so that a timeout no longer prints a Java stack trace (the `try ... catch (IOException e)` of line 118 to 120). Doc 16 uses the same file, and the two copies were checked to be identical.
- The `lint_real_world` run reads two Jenkinsfiles that happen to exist in third-party packages on this machine; they are not shown in full here because they are not part of this doc's files, and their path is printed in [section 3](15%20the%20jenkinsfile_1.md#3-pipeline-agent-stages-and-steps).

### Connecting back

The simple version said "run for real, stand-in, documentation, not touched". The four tables are those four lists. The one fact to remember is the same as doc 14's: **no Jenkins ran; everything that could run did, and every Jenkins statement names its page.** [Doc 16](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_7.md#13-how-the-output-in-this-doc-was-actually-captured) lists its own runs the same way.

---

## 13. Interview questions and practice questions

### Simple version

These are the questions an interviewer asks about the Jenkinsfile, each with a short answer and the section that holds the proof, followed by practice questions. The practice file has eight of the practice questions solved with real commands.

### Real-life example

Revising before an exam: first say the answer aloud, then open the page and check. A wrong answer teaches more than a lucky one, so cover the answers below and write yours first.

### Real-world use case

In a Jenkins interview, after the vocabulary of [doc 14](14%20cicd%20and%20jenkins%20architecture_3.md#10-interview-questions-and-practice-questions), the questions become "show me a pipeline": declarative or scripted, what is in `post`, how a secret is used, what to do when a build is red. The short answers below are the ones to have ready.

### Technical deep dive

**1. Interview questions.**

1. **What is a Jenkinsfile?** A text file in the repository that describes the pipeline of the project (agent, stages, steps, post actions), so the pipeline is versioned and reviewed with the code. → [section 2](15%20the%20jenkinsfile_1.md#2-declarative-against-scripted-pipelines)
2. **Declarative or scripted, and why?** Declarative has a fixed shape that Jenkins checks before the run and is the usual choice; scripted is free Groovy and used for logic that does not fit, often hidden in a shared library. → [section 2](15%20the%20jenkinsfile_1.md#2-declarative-against-scripted-pipelines)
3. **What are the four parts of the skeleton?** `pipeline`, `agent`, `stages` (each `stage` with `steps`), and optionally `post`. A stage has exactly one of `steps`, `stages`, `parallel` or `matrix`. → [section 3](15%20the%20jenkinsfile_1.md#3-pipeline-agent-stages-and-steps)
4. **What does `agent any` mean, and what does `agent { label 'linux' }` change?** `any` accepts any available agent; the label restricts the build to agents carrying it and waits in the queue if none is free. → [section 3](15%20the%20jenkinsfile_1.md#3-pipeline-agent-stages-and-steps), [doc 14](14%20cicd%20and%20jenkins%20architecture_1.md#3-jenkins-architecture-controller-agents-executors-and-labels)
5. **What is the difference between `stash` and `archiveArtifacts`?** `stash` keeps files for later stages of the same build; `archiveArtifacts` keeps them with the build record for people and other jobs. → [section 4](15%20the%20jenkinsfile_2.md#4-the-everyday-steps-sh-stash-archiveartifacts-junit-and-tools)
6. **What are the post conditions and in which order do they run?** `always`, `changed`, `fixed`, `regression`, `aborted`, `failure`, `success`, `unstable`, `unsuccessful`, `cleanup` (last). → [section 5](15%20the%20jenkinsfile_2.md#5-post-always-success-and-failure)
7. **Where do you put cleanup and notifications?** In `post`: `always` for reports and stopping containers, `failure` to tell people, `cleanup` to delete files. → [section 5](15%20the%20jenkinsfile_2.md#5-post-always-success-and-failure)
8. **What is the difference between `environment`, `parameters` and `options`?** `environment` sets variables, `parameters` asks the person who starts the build for values (read as `params.NAME`), `options` sets build behaviour (`timeout`, `retry`, `timestamps`, `disableConcurrentBuilds`). → [section 6](15%20the%20jenkinsfile_2.md#6-environment-parameters-and-options)
9. **How do you run a stage only on one branch?** `when { branch 'main' }`; `anyOf`, `allOf`, `not` and `expression` combine conditions; `beforeAgent true` evaluates before an agent is allocated. → [section 7](15%20the%20jenkinsfile_3.md#7-when-parallel-and-input)
10. **How do you ask for approval before a deploy?** The `input` directive or step; give it a `message` and a `submitter`, and wrap it in a `timeout` so it does not wait for ever. → [section 7](15%20the%20jenkinsfile_3.md#7-when-parallel-and-input)
11. **What does `parallel` do and what does `failFast` change?** It runs stages side by side; by default the others finish even if one fails, with `failFast true` the others are stopped. → [section 7](15%20the%20jenkinsfile_3.md#7-when-parallel-and-input)
12. **How do you use a password in a pipeline?** Store it as a credential, refer to it by id with `withCredentials` or `credentials()`, and use single-quoted `sh` so the shell, not Groovy, reads it. → [section 8](15%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them)
13. **Does Jenkins hide secrets in the log?** It masks the exact text; a reversed, partly printed or base64-encoded secret is not masked. → [section 8](15%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them)
14. **Why are double quotes dangerous in `sh`?** Groovy expands `${...}` before the shell runs: a secret lands in the command line, and a value with `;` can run extra commands. → [section 8](15%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them)
15. **A build failed. How do you find the cause?** Read the final line, find the first `ERROR`, read upward to the `+` command, read its output. → [section 9](15%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures)
16. **What does exit code 127 mean?** Command not found: the tool is not installed on the agent, so check the label or the image. → [section 9](15%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures)
17. **What does "No such DSL method" mean?** The step is not provided by an installed plugin, or its name is wrong. → [section 9](15%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures)
18. **A build is stuck with "Still waiting to schedule task". Why?** No online agent has the label, or all of its executors are busy. → [section 9](15%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures), [doc 14](14%20cicd%20and%20jenkins%20architecture_1.md#3-jenkins-architecture-controller-agents-executors-and-labels)
19. **What is a shared library?** A repository of steps in `vars/` (and classes in `src/`) that Jenkinsfiles load with `@Library('name@version') _`; pin a version so a change cannot break every pipeline at once. → [section 10](15%20the%20jenkinsfile_4.md#10-shared-libraries-and-multibranch-pipelines)
20. **What is a multibranch pipeline?** A job that scans a repository and makes one job per branch (and pull request) that has a Jenkinsfile; `BRANCH_NAME` tells the file which branch it runs on. → [section 10](15%20the%20jenkinsfile_4.md#10-shared-libraries-and-multibranch-pipelines)
21. **Did you run real Jenkins for these answers?** No. The commands ran on a stand-in runner; the Jenkins statements come from the documentation pages named in [section 12](#12-how-the-output-in-this-doc-was-actually-captured). → [section 11](#11-the-stand-in-tools-in-full-the-runner-and-the-checker-used-for-every-output-in-this-doc), [section 12](#12-how-the-output-in-this-doc-was-actually-captured)

**2. Practice questions.** The practice file `15 the jenkinsfile.sh` has the first eight solved with real commands and outputs. Try them first without looking.

1. Write a small declarative Jenkinsfile and check its shape with the checker; then remove the `agent` and read the error. ([section 3](15%20the%20jenkinsfile_1.md#3-pipeline-agent-stages-and-steps))
2. Show with the shell why a value with `;` inside a double-quoted string runs a second command, and how an environment variable avoids it. ([section 8](15%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them))
3. Make the three common failures by hand (`command not found`, exit code 1, a file that is not executable) and read the exit codes 127, 1 and 126. ([section 9](15%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures))
4. Write a table in Python that tells which post conditions fire for each pair of (previous result, current result). ([section 5](15%20the%20jenkinsfile_2.md#5-post-always-success-and-failure))
5. Write the retry loop of a flaky command in shell, and print each attempt. ([section 9](15%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures))
6. Mask a secret in a log by exact text, then show three forms of it that are not masked. ([section 8](15%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them))
7. Check a Jenkinsfile whose `post` has two blocks on one line, and fix it. ([section 9](15%20the%20jenkinsfile_4.md#9-reading-a-console-log-and-common-failures))
8. Build the folder of a shared library, list the steps it defines, and read the name and version from an `@Library` line. ([section 10](15%20the%20jenkinsfile_4.md#10-shared-libraries-and-multibranch-pipelines))
9. Write a `when` block that runs a stage on `main` or on any branch starting with `release-`, and say when `beforeAgent true` matters. ([section 7](15%20the%20jenkinsfile_3.md#7-when-parallel-and-input))
10. Write a `post` block that cleans the workspace and tells the team only when a build that used to pass starts to fail. ([section 5](15%20the%20jenkinsfile_2.md#5-post-always-success-and-failure))
11. Write the `withCredentials` block that logs in to the registry with `registry-creds` without putting the password in a command line. ([section 8](15%20the%20jenkinsfile_3.md#8-credentials-in-a-pipeline-and-how-jenkins-hides-them))
12. Explain in four sentences why a library should be pinned to a tag, and what it costs. ([section 10](15%20the%20jenkinsfile_4.md#10-shared-libraries-and-multibranch-pipelines))

### Connecting back

The simple version said "short answers, each with its proof, then practice". Twenty-one questions cover the skeleton, the steps, the post section, the settings, the flow, credentials, reading logs and shared libraries; twelve practice questions cover the same ground by doing, and the practice file solves eight of them. [Doc 16](16%20jenkins%20pipeline%20for%20the%20fastapi%20app_1.md) puts the Jenkinsfile into the real job for the Accounts API, with the shared names.
