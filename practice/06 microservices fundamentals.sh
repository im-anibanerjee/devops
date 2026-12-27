# 06 microservices fundamentals: solved practice questions
# each question runs a small python program of the folder microservices/fundamentals, or a few lines of python or shell
# run one question at a time (copy its commands) or the whole file with: bash "06 microservices fundamentals.sh"
# it needs a bash shell (linux, macos, wsl or git bash on windows) and python 3.10 or newer
# install the packages once with: pip install fastapi uvicorn httpx
# before you start, set FUND to the folder microservices/fundamentals of your copy of the devops repo, for example:
#   export FUND="$HOME/devops/microservices/fundamentals"
# every command begins with: cd "$FUND"
# the programs start their own small services as processes on ports 20600 to 20699, so keep those ports free
# question 7 also uses docker; the base image there is pybase:2, a stand-in built on the machine that wrote this doc
# on your own machine use python:3.13-slim wherever pybase:2 is written, the commands are the same
# there is no message broker in this file: the queue of question 2 is a python queue inside one program, an illustration
# the multi-line blocks that start with : <<'NOTES' are shell comments, the same job the triple-quote notes do in python files
# the outputs were printed when each question was run for real; times, process ids and ports in your run will differ

#1. measure what the network costs, and what a shared database does to a team.
# a function call against an http call
cd "$FUND" && python3 call_cost.py
# a shared database against a database per service
cd "$FUND" && python3 shared_db_demo.py
: <<'NOTES'
call_cost.py does the same tiny job as a function call and as an http call to a service in another process
the function call costs fractions of a microsecond, the http call milliseconds, so thousands of times more
the exact ratio changes on every run, the size of the gap is the lesson
shared_db_demo.py scene a: billing reads the accounts table directly and breaks when the column is renamed
scene b: billing asks the accounts service over http and never notices the rename
the rule: every service owns its data and others use its api

try_it_out 1: a function call against an http call
    command:
        cd "$FUND" && python3 call_cost.py
    output:
        function call inside one program :       0.10 microseconds each  (100000 calls)
        http call, connection kept open   :    2022.77 microseconds each  (300 calls, same machine)
        so the network call on the same machine is about 20,462 times slower; between two machines it is slower again

try_it_out 2: a shared database against a database per service
    command:
        cd "$FUND" && python3 shared_db_demo.py
    output:
        === A. shared database: the billing service reads the accounts table directly ===
        billing report before the change: [('Asha', 100.0), ('Ben', 50.0)]
        the accounts team renames balance to balance_cents (a good change for them: money should not be a float)
        billing report after the change: FAILED with OperationalError - no such column: balance

        === B. database per service: billing asks the accounts service over http ===
        billing report before the change: [('Asha', 100.0), ('Ben', 50.0)]
        the accounts team makes the same rename inside its own database, and updates its own api code
        billing report after the change : [('Asha', 100.0), ('Ben', 50.0)]
        billing was not touched, not redeployed, and not even told
NOTES

#2. compare a request that does slow work itself with one that uses a queue, then watch two services disagree.
# synchronous against a queue
cd "$FUND" && python3 queue_demo.py
# no join, eventual consistency, a lost event
cd "$FUND" && python3 data_demo.py
: <<'NOTES'
scene a of queue_demo.py sends three emails inside the request, so the user waits for all of them
scene b puts three messages in a queue and answers at once, a worker thread sends the emails afterwards
scene c shows the limit of this illustration: a queue in a program memory dies with the program
a real broker is a separate program that keeps messages, none is used here
data_demo.py scene 1 joins in the caller, one call per order against one batch call
scene 2 shows eventual consistency: the report service catches up 0.8 seconds later
scene 3 shows an event that was lost: the two services disagree for good

try_it_out 1: synchronous against a queue
    command:
        cd "$FUND" && python3 queue_demo.py
    output:
        --- A. synchronous: the transfer request sends the 3 emails itself, then answers ---
        [ 0.3s]   email sent to asha
        [ 0.6s]   email sent to ben
        [ 0.9s]   email sent to chitra
        [ 0.9s] answer to the user after 0.90s
        --- B. with a queue: the request drops 3 messages in the queue and answers at once ---
        [ 0.0s] answer to the user after 0.0000s (the emails are not sent yet)
        [ 0.3s]   email sent to asha
        [ 0.6s]   email sent to ben
        [ 0.9s]   email sent to chitra
        [ 0.9s] the worker has finished all the emails
        --- C. what the queue does not give you: a message that lives in a program's memory dies with the program ---
        process 1 put 3 messages in its queue, then it exits
        process 2 starts and finds 0 messages
        a real broker keeps the messages outside the programs (in memory of its own, usually also on disk) until a consumer confirms it processed one

try_it_out 2: no join, eventual consistency, a lost event
    command:
        cd "$FUND" && python3 data_demo.py
    output:
        === 1. there is no JOIN across two services, the calling code puts the pieces together ===
        first 3 rows: [(100, 'Asha', 1000), (101, 'Ben', 2000), (102, 'Chitra', 3000)]
        one call per order  : 10 calls to the customer service,   24.7 ms
        one batch call      :  1 calls to the customer service,    1.8 ms, same rows: True

        === 2. eventual consistency: the order is saved now, the report catches up a moment later ===
        [0.00s] right after the order is saved     orders service: 1 orders | report service: 0 orders, 0 cents
        [0.80s] 0.8 s later                        orders service: 1 orders | report service: 1 orders, 2500 cents

        === 3. the same flow when the reporter crashes before it handles the event ===
        [1.80s] 1 s after the second order         orders service: 2 orders | report service: 1 orders, 2500 cents
        the two services now disagree for good: nothing will fix it unless something resends the event
NOTES

#3. put one gateway in front of two services and watch it route, refuse and report.
# route, refuse and report
cd "$FUND" && python3 gateway_demo.py
# the line that checks the key
cd "$FUND" && grep -n 'x-api-key' mini_gateway.py
: <<'NOTES'
gateway_demo.py starts two services and a gateway on port 20620 and sends six requests to the gateway only
401 means the key is missing or wrong, the request never reached a service
404 means the name is not a known service
502 means the gateway could not reach the service, here because it was stopped
the other service keeps answering, one stopped service does not close the door
the api key is a made up test value, the grep shows the one line that checks it

try_it_out 1: route, refuse and report
    command:
        cd "$FUND" && python3 gateway_demo.py
    output:
        GET /users/work  without a key                 -> 401 {"error":"invalid_api_key"}
        GET /users/work  with the key                  -> 200 {"name":"users","chain":["users"]}
        GET /orders/work with the key                  -> 200 {"name":"orders","chain":["orders"]}
        GET /billing/work with the key (no such service) -> 404 {"error":"no such service"}
        GET /orders/work, orders service stopped       -> 502 {"error":"service unavailable"}
        GET /users/work, users service still fine      -> 200 {"name":"users","chain":["users"]}
        callers only know port 20620 - the two services could move, grow or be replaced behind it

try_it_out 2: the line that checks the key
    command:
        cd "$FUND" && grep -n 'x-api-key' mini_gateway.py
    output:
        20:    if request.headers.get("x-api-key") != "key-made-up-test-value":
NOTES

#4. run a saga that works, one that fails and rolls back, and one of your own with three steps.
# the transfer saga
cd "$FUND" && python3 saga_demo.py
# a three step saga of your own
rm -rf /tmp/p4 && mkdir -p /tmp/p4 && cd "$FUND" && sed -n 4,21p saga_demo.py > /tmp/p4/saga_lib.py && cd /tmp/p4 && python3 - <<'PY'
from saga_lib import StepFailed, run_saga

def fail():
    raise StepFailed("stock is empty")

steps = [("reserve stock", lambda: None, lambda: None),
         ("charge card", lambda: None, lambda: None),
         ("ship parcel", fail, lambda: None)]
print(run_saga(steps))
PY
# clean up
rm -rf /tmp/p4; echo cleaned
: <<'NOTES'
a saga is a list of steps, each with an undo
when a step fails the undos of the earlier steps run in reverse order
saga_demo.py shows the transfer with a frozen target account
the second part copies lines 4 to 21 of saga_demo.py into a small library and builds a three step saga that fails at the third step
expect two undos, the second step first, then the first
between a step and its undo the data is in a half finished state that other readers can see

try_it_out 1: the transfer saga
    command:
        cd "$FUND" && python3 saga_demo.py
    output:
        --- a transfer that works ---
        start: {'asha': 10000, 'ben': 500}
        do   debit asha
        do   credit ben
        completed: {'asha': 7500, 'ben': 3000}
        --- a transfer whose second step fails ---
        start: {'asha': 10000, 'ben': 500}
        do   debit asha
        do   credit ben
        FAIL credit ben: account of ben is frozen
        undo debit asha
        rolled back by compensation: {'asha': 10000, 'ben': 500}
        --- note: between 'do debit asha' and 'undo debit asha' the money really was missing from asha's account ---
        --- a saga is not a database transaction: other readers can see the half-finished state ---

try_it_out 2: a three step saga of your own
    command:
        rm -rf /tmp/p4 && mkdir -p /tmp/p4 && cd "$FUND" && sed -n 4,21p saga_demo.py > /tmp/p4/saga_lib.py && cd /tmp/p4 && python3 - <<'PY'
        from saga_lib import StepFailed, run_saga
        
        def fail():
            raise StepFailed("stock is empty")
        
        steps = [("reserve stock", lambda: None, lambda: None),
                 ("charge card", lambda: None, lambda: None),
                 ("ship parcel", fail, lambda: None)]
        print(run_saga(steps))
        PY
    output:
        do   reserve stock
        do   charge card
        do   ship parcel
        FAIL ship parcel: stock is empty
        undo charge card
        undo reserve stock
        rolled back by compensation

try_it_out 3: clean up
    command:
        rm -rf /tmp/p4; echo cleaned
    output:
        cleaned
NOTES

#5. see a timeout, a retry with backoff and jitter, and why jitter is needed.
# a timeout
cd "$FUND" && python3 resilience_demo.py timeout
# retry with backoff and with jitter
cd "$FUND" && python3 resilience_demo.py retry
# twenty clients with and without jitter
cd "$FUND" && python3 resilience_demo.py jitter
# the backoff ceilings for base 0.5
python3 -c "print([0.5 * 2 ** n for n in range(6)])"
: <<'NOTES'
resilience_demo.py starts a flaky service on port 20610 and runs one demo by name
timeout: the same slow service, one caller waits for ever, one gives up after half a second
retry: the service fails three times then works, the waits double (0.2, 0.4, 0.8 seconds) without jitter
with jitter each wait is a random number up to that ceiling
jitter: twenty clients that fail together come back together unless they add randomness, this one is computed with a seeded generator and needs no network
the last command prints the ceilings of exponential backoff for base 0.5 seconds

try_it_out 1: a timeout
    command:
        cd "$FUND" && python3 resilience_demo.py timeout
    output:

        === timeout ===
        the service answers after 3 seconds
          timeout=None: result 200 after 3.02s
          timeout=0.5: result ReadTimeout after 0.52s
        the service is the same, the caller chose how long to wait

try_it_out 2: retry with backoff and with jitter
    command:
        cd "$FUND" && python3 resilience_demo.py retry
    output:

        === retry ===
        the service fails its first 3 calls, then works
        retry with exponential backoff, no jitter, base 0.2s:
          attempt 1: failed (status 503)
          waiting 0.20s before attempt 2  (ceiling 0.20s)
          attempt 2: failed (status 503)
          waiting 0.40s before attempt 3  (ceiling 0.40s)
          attempt 3: failed (status 503)
          waiting 0.80s before attempt 4  (ceiling 0.80s)
          attempt 4: ok
        retry with full jitter, same base:
          attempt 1: failed (status 503)
          waiting 0.06s before attempt 2  (ceiling 0.20s)
          attempt 2: failed (status 503)
          waiting 0.06s before attempt 3  (ceiling 0.40s)
          attempt 3: failed (status 503)
          waiting 0.52s before attempt 4  (ceiling 0.80s)
          attempt 4: ok
        calls that reached the service in the second run: 4

try_it_out 3: twenty clients with and without jitter
    command:
        cd "$FUND" && python3 resilience_demo.py jitter
    output:

        === jitter ===
        20 clients all fail at the same moment and all back off, base 1 s: first retry after up to 1 s, second after up to 2 s more
          jitter=False first retry :  1 distinct moments, busiest 0.1 s window gets 20 of the 20 requests
          jitter=False second retry:  1 distinct moments, busiest 0.1 s window gets 20 of the 20 requests
          jitter=True  first retry : 20 distinct moments, busiest 0.1 s window gets  5 of the 20 requests
          jitter=True  second retry: 20 distinct moments, busiest 0.1 s window gets  3 of the 20 requests

try_it_out 4: the backoff ceilings for base 0.5
    command:
        python3 -c "print([0.5 * 2 ** n for n in range(6)])"
    output:
        [0.5, 1.0, 2.0, 4.0, 8.0, 16.0]
NOTES

#6. watch a circuit breaker change state, a repeated payment charged once, and a bulkhead protect a fast call.
# the circuit breaker
cd "$FUND" && python3 resilience_demo.py breaker
# idempotency keys
cd "$FUND" && python3 resilience_demo.py idempotency
# the bulkhead
cd "$FUND" && python3 resilience_demo.py bulkhead
: <<'NOTES'
breaker: three failures open it for two seconds, calls 4 and 5 are refused without touching the service
after the pause it goes half open, one trial call works, and it closes
idempotency: the answer is slower than the caller patience, so the caller sends the charge again
without a key the customer is charged three times, with the same key on every attempt it is charged once
bulkhead: eight slow calls and three fast calls share four threads
without a bulkhead the fast calls wait about four seconds, with a bulkhead of two they finish at once and six slow calls are refused

try_it_out 1: the circuit breaker
    command:
        cd "$FUND" && python3 resilience_demo.py breaker
    output:

        === breaker ===
        breaker: 3 failures open it for 2 seconds, the service is down, then comes back
          call 1: service failed            (the service received 1 call)
          call 2: service failed            (the service received 1 call)
          [  0.1s] breaker closed -> open
          call 3: service failed            (the service received 1 call)
          call 4: refused by the breaker    (the service received 0 call)
          call 5: refused by the breaker    (the service received 0 call)
          the service is repaired, waiting 2.2 seconds
          [  2.4s] breaker open -> half_open
          [  2.4s] breaker half_open -> closed
          call 6: ok                        (the service received 1 call)
          call 7: ok                        (the service received 1 call)

try_it_out 2: idempotency keys
    command:
        cd "$FUND" && python3 resilience_demo.py idempotency
    output:

        === idempotency ===
        a charge call whose answer is slower than the caller's patience, so the caller retries
          idempotency key NOT sent:
            attempt 1: timed out
            attempt 2: timed out
            attempt 3 (after waiting): {'charge_id': 'ch_3', 'replayed': False}
            charges really made: 3 ['ch_1', 'ch_2', 'ch_3']
          idempotency key sent:
            attempt 1: timed out
            attempt 2: {'charge_id': 'ch_1', 'replayed': True}
            attempt 3 (after waiting): {'charge_id': 'ch_1', 'replayed': True}
            charges really made: 1 ['ch_1']

try_it_out 3: the bulkhead
    command:
        cd "$FUND" && python3 resilience_demo.py bulkhead
    output:

        === bulkhead ===
        one worker pool of 4 threads serves two dependencies: /slow (2 s) and /fast. 8 slow calls arrive, then 3 fast ones
          bulkhead=False: the 3 fast calls were all done 3.88s after they were asked for; slow calls: 8 ok, 0 refused at once
          bulkhead=True: the 3 fast calls were all done 0.04s after they were asked for; slow calls: 2 ok, 6 refused at once
NOTES

#7. look up a service by name: a registry in memory, then names inside a docker network.
# the registry
cd "$FUND" && python3 discovery_demo.py
# clean any leftover from an earlier try
docker rm -f d06-web1 d06-web2 >/dev/null 2>&1; docker network rm d06-net >/dev/null 2>&1; echo ready
# names in a docker network
cd "$FUND" && bash discovery_docker.sh 2>&1 | sed 's/^[0-9a-f]\{64\}$/<id>/'
: <<'NOTES'
discovery_demo.py is an in memory registry: instances register and send heartbeats, a lookup returns the live ones
round robin hands out the addresses in turn, a silent instance is dropped after its time to live
discovery_docker.sh uses a real user defined network and a real alias shared by two containers
the alias resolves to both addresses, an unknown name fails with name or service not known
the sed in the last command only replaces the long ids that docker prints by the word id, ip addresses in your run will differ, names will not
docker must be running, the script removes its containers and its network at the end

try_it_out 1: the registry
    command:
        cd "$FUND" && python3 discovery_demo.py
    output:
        registered: ['10.0.0.11:8000', '10.0.0.12:8000', '10.0.0.13:8000']
        six calls to the name 'accounts', round robin: ['10.0.0.11:8000', '10.0.0.12:8000', '10.0.0.13:8000', '10.0.0.11:8000', '10.0.0.12:8000', '10.0.0.13:8000']
        instance 3 stopped sending heartbeats 1.2 s ago, the lookup now gives: ['10.0.0.11:8000', '10.0.0.12:8000']
        the caller never wrote an address: it asked for a name, and the answer follows the instances that are alive

try_it_out 2: clean any leftover from an earlier try
    command:
        docker rm -f d06-web1 d06-web2 >/dev/null 2>&1; docker network rm d06-net >/dev/null 2>&1; echo ready
    output:
        ready

try_it_out 3: names in a docker network
    command:
        cd "$FUND" && bash discovery_docker.sh 2>&1 | sed 's/^[0-9a-f]\{64\}$/<id>/'
    output:
        <id>
        <id>
        <id>
        /d06-web1 172.18.0.2
        /d06-web2 172.18.0.3
        d06-web1 -> ['172.18.0.2']
        web -> ['172.18.0.2', '172.18.0.3']
        nothing-here -> lookup failed: [Errno -2] Name or service not known
        GET http://web:8000/ -> 200
        d06-net
NOTES

#8. follow one request through three services with a correlation id, and read logs, metrics and config.
# a call chain, its logs and its metrics
cd "$FUND" && python3 chain_demo.py
# unstructured against structured log lines
cd "$FUND" && python3 observe_demo.py
# three twelve factor rules
cd "$FUND" && python3 twelve_demo.py
: <<'NOTES'
chain_demo.py starts shop, orders and inventory, sends one request with the header x-correlation-id and prints the log lines that carry it
the ms values are nested, shop waits for orders which waits for inventory
when inventory stops, orders and shop both answer 502, the failure travels up the chain
the metrics are written by hand in the text format that prometheus reads, prometheus itself is not used
observe_demo.py compares made up unstructured lines with structured lines, it is an illustration
twelve_demo.py shows config from the environment, state in a file instead of memory, and logs on standard output

try_it_out 1: a call chain, its logs and its metrics
    command:
        cd "$FUND" && python3 chain_demo.py
    output:
        --- the chain shop -> orders -> inventory, each does 0.1 s of work ---
        200 {'name': 'shop', 'chain': ['shop', 'orders', 'inventory']} 0.39s
        --- the same request, one log line per service, found by its correlation id ---
        15:00:45 service=shop cid=demo-0001 event=request path=/work status=200 ms=380
        15:00:45 service=orders cid=demo-0001 event=request path=/work status=200 ms=241
        15:00:45 service=inventory cid=demo-0001 event=request path=/work status=200 ms=102
        --- the last service in the chain stops ---
        502 {'name': 'shop', 'error': 'http://127.0.0.1:20612 answered 502'} 0.26s
        --- shop answers 502 because orders answered 502, because inventory refused the connection ---
        --- metrics of the orders service (hand-written prometheus text format) ---
        http_requests_total{service="orders"} 2
        http_request_errors_total{service="orders"} 1
        http_request_duration_seconds_bucket{service="orders",le="0.01"} 0
        http_request_duration_seconds_bucket{service="orders",le="0.05"} 0
        http_request_duration_seconds_bucket{service="orders",le="0.1"} 0
        http_request_duration_seconds_bucket{service="orders",le="0.5"} 2
        http_request_duration_seconds_bucket{service="orders",le="1.0"} 2
        http_request_duration_seconds_sum{service="orders"} 0.361
        --- availability arithmetic (computed, not measured) ---
        each of 3 services up 99.9% of the time -> a request needing all 3 works 99.70% of the time
        each of 3 services up 99.0% of the time -> a request needing all 3 works 97.03% of the time

try_it_out 2: unstructured against structured log lines
    command:
        cd "$FUND" && python3 observe_demo.py
    output:
        question: how many transfers completed, and how long did they take?
          unstructured text: needed a hand-written pattern per line shape -> 2 completed, ms [59, 41]
          structured fields: filter on a field, read another               -> 2 completed, ms [59, 41]
        question: why did b39599b7ef fail?
          unstructured text: transfer b39599b7ef failed: account 2 is frozen
          structured fields: {"event": "transfer_state", "transfer_id": "b39599b7ef", "state": "COMPENSATED", "reason": "account_frozen", "cid": "d88d1902b4b3"}

try_it_out 3: three twelve factor rules
    command:
        cd "$FUND" && python3 twelve_demo.py
    output:
        === factor III, config in the environment: one program, two settings ===
          NAME=svc-dev DELAY=0: answered svc-dev in 19 ms
          NAME=svc-prod DELAY=0.3: answered svc-prod in 315 ms
        === factor VI, stateless processes: a counter kept in memory against one kept in a file, across a real restart ===
          first run, 3 requests   : memory counter 3 | file counter 3
          restarted, 0 requests   : memory counter 0 | file counter 3
        === factor XI, logs are a stream: the service only prints, something else decides where lines go ===
          the service wrote one line to its standard output, nothing else:
            15:00:48 service=svc-log cid=69f0e25e event=request path=/work status=200 ms=1
NOTES
