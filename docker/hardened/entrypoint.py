"""
entrypoint.py: turn NAME_FILE variables into NAME variables, then start the real command.

why: a secret is better delivered as a mounted file than as an environment variable
     (a file does not show up in docker inspect or in a compose config printout)
how:  SECRET_KEY_FILE=/run/secrets/secret_key  ->  SECRET_KEY=<the content of that file>
      the same convention the official postgres image uses for POSTGRES_PASSWORD_FILE
end:  os.execvp replaces this process with the command, so uvicorn keeps being process 1
"""
import os
import sys

for name in sorted(os.environ):
    if name.endswith("_FILE") and len(name) > 5:
        target = name[:-5]
        if target in os.environ:
            sys.exit(f"entrypoint: both {target} and {name} are set, use only one")
        try:
            with open(os.environ[name]) as handle:
                os.environ[target] = handle.read().rstrip("\n")
        except OSError as exc:
            sys.exit(f"entrypoint: cannot read {name}={os.environ[name]}: {exc}")

if len(sys.argv) < 2:
    sys.exit("entrypoint: no command given")
os.execvp(sys.argv[1], sys.argv[1:])
