# 07 microservices in practice: solved practice questions
# each question runs the four services of the folder microservices/accounts-services, or a tool from its tools folder
# run one question at a time (copy its commands) or the whole file with: bash "07 microservices in practice.sh"
# it needs a bash shell (linux, macos, wsl or git bash on windows), curl and python 3.10 or newer
# install the packages once with: pip install fastapi uvicorn httpx
# before you start, set SVC to the folder microservices/accounts-services of your copy of the devops repo, for example:
#   export SVC="$HOME/devops/microservices/accounts-services"
# the services use ports 20700 to 20703 on 127.0.0.1, so keep those ports free (question 8 also uses 20704)
# questions 1 to 4 start the four services as processes and stop them at the end of the question
# if a question stops half way, stop the services with: kill $(cat /tmp/d07-p.pid)
# question 8 uses docker; the base image there is pybase:2, a stand-in built on the machine that wrote this doc
# on your own machine use the file Dockerfile (python:3.13-slim and a real pip install) instead of Dockerfile.offline
# and leave out the wheels folder: the commands are otherwise the same
# the api key and the webhook secret are made-up test values, do not use them anywhere real
# the multi-line blocks that start with : <<'NOTES' are shell comments, the same job the triple-quote notes do in python files
# the outputs were printed when each question was run for real; times, ids and ports in your run will differ

#1. start the four services and make a first transfer through the gateway.
# start the stack in the background
cd "$SVC"; PYTHONUNBUFFERED=1 nohup python3 tools/localstack.py > /tmp/d07-p.out 2>&1 < /dev/null & echo $! > /tmp/d07-p.pid; for i in $(seq 1 60); do grep -q "stack up" /tmp/d07-p.out 2>/dev/null && break; sleep 0.5; done; cat /tmp/d07-p.out
# a request without the key
curl -s -w " (status %{http_code})\n" http://127.0.0.1:20700/accounts
# create two accounts
curl -s -X POST http://127.0.0.1:20700/accounts -H "X-API-Key: key-made-up-test-value" -H "Content-Type: application/json" -d '{"holder":"Asha","balance_cents":10000}'; echo; curl -s -X POST http://127.0.0.1:20700/accounts -H "X-API-Key: key-made-up-test-value" -H "Content-Type: application/json" -d '{"holder":"Ben","balance_cents":500}'; echo
# move 2500 cents from Asha to Ben
curl -s -X POST http://127.0.0.1:20700/transfers -H "X-API-Key: key-made-up-test-value" -H "Content-Type: application/json" -d '{"from_account_id":1,"to_account_id":2,"amount_cents":2500}'; echo
# the balances and the message
curl -s http://127.0.0.1:20700/accounts -H "X-API-Key: key-made-up-test-value"; echo; curl -s http://127.0.0.1:20700/notifications -H "X-API-Key: key-made-up-test-value"; echo
# stop the stack
kill $(cat /tmp/d07-p.pid); sleep 2; rm -f /tmp/d07-p.pid; echo stopped
: <<'NOTES'
tools/localstack.py starts gateway, accounts, transfers and notifications as four processes on ports 20700 to 20703
each service gets its own sqlite file and its own log file in one temporary folder, printed on the first line
only the gateway is meant to be called by a client, it checks the api key and routes by the first word of the path
the first request has no key and is refused with 401
money is whole cents, not decimals, so 10000 means 100.00
after the transfer the balances changed in the accounts service and a message appeared in the notifications service
the last command stops the four processes

try_it_out 1: start the stack in the background
    command:
        cd "$SVC"; PYTHONUNBUFFERED=1 nohup python3 tools/localstack.py > /tmp/d07-p.out 2>&1 < /dev/null & echo $! > /tmp/d07-p.pid; for i in $(seq 1 60); do grep -q "stack up" /tmp/d07-p.out 2>/dev/null && break; sleep 0.5; done; cat /tmp/d07-p.out
    output:
        stack up, logs and databases in /tmp/d07-stack-7mcfjs6i

try_it_out 2: a request without the key
    command:
        curl -s -w " (status %{http_code})\n" http://127.0.0.1:20700/accounts
    output:
        {"error":"invalid_api_key"} (status 401)

try_it_out 3: create two accounts
    command:
        curl -s -X POST http://127.0.0.1:20700/accounts -H "X-API-Key: key-made-up-test-value" -H "Content-Type: application/json" -d '{"holder":"Asha","balance_cents":10000}'; echo; curl -s -X POST http://127.0.0.1:20700/accounts -H "X-API-Key: key-made-up-test-value" -H "Content-Type: application/json" -d '{"holder":"Ben","balance_cents":500}'; echo
    output:
        {"id":1,"holder":"Asha","balance_cents":10000,"frozen":false}
        {"id":2,"holder":"Ben","balance_cents":500,"frozen":false}

try_it_out 4: move 2500 cents from Asha to Ben
    command:
        curl -s -X POST http://127.0.0.1:20700/transfers -H "X-API-Key: key-made-up-test-value" -H "Content-Type: application/json" -d '{"from_account_id":1,"to_account_id":2,"amount_cents":2500}'; echo
    output:
        {"id":"a2066d834b","from_id":1,"to_id":2,"amount_cents":2500,"state":"COMPLETED","reason":null,"correlation_id":"842b8f73e139"}

try_it_out 5: the balances and the message
    command:
        curl -s http://127.0.0.1:20700/accounts -H "X-API-Key: key-made-up-test-value"; echo; curl -s http://127.0.0.1:20700/notifications -H "X-API-Key: key-made-up-test-value"; echo
    output:
        [{"id":1,"holder":"Asha","balance_cents":7500,"frozen":false},{"id":2,"holder":"Ben","balance_cents":3000,"frozen":false}]
        [{"id":1,"event_id":"a2066d834b:COMPLETED","transfer_id":"a2066d834b","message":"transfer a2066d834b of 2500 cents completed"}]

try_it_out 6: stop the stack
    command:
        kill $(cat /tmp/d07-p.pid); sleep 2; rm -f /tmp/d07-p.pid; echo stopped
    output:
        stopped
NOTES

#2. find every log line of one request by its correlation id.
# start the stack and create two accounts
cd "$SVC"; PYTHONUNBUFFERED=1 nohup python3 tools/localstack.py > /tmp/d07-p.out 2>&1 < /dev/null & echo $! > /tmp/d07-p.pid; for i in $(seq 1 60); do grep -q "stack up" /tmp/d07-p.out 2>/dev/null && break; sleep 0.5; done; cat /tmp/d07-p.out; curl -s -o /dev/null -X POST http://127.0.0.1:20700/accounts -H "X-API-Key: key-made-up-test-value" -H "Content-Type: application/json" -d '{"holder":"Asha","balance_cents":10000}'; curl -s -o /dev/null -X POST http://127.0.0.1:20700/accounts -H "X-API-Key: key-made-up-test-value" -H "Content-Type: application/json" -d '{"holder":"Ben","balance_cents":500}'; echo accounts ready
# send a transfer and keep the id from the response header
curl -s -i -X POST http://127.0.0.1:20700/transfers -H "X-API-Key: key-made-up-test-value" -H "Content-Type: application/json" -d '{"from_account_id":1,"to_account_id":2,"amount_cents":2500}' | tr -d "\r" | grep -i -E "^HTTP|^x-correlation-id" | tee /tmp/d07-p.cid; sleep 0.5
# all the lines of that request, in time order
DIR=$(awk '{print $NF}' /tmp/d07-p.out | head -1); CID=$(grep -i x-correlation-id /tmp/d07-p.cid | awk '{print $2}'); grep -h "cid=$CID" $DIR/*.log | sort | cut -c1-190
# how many lines each service wrote
DIR=$(awk '{print $NF}' /tmp/d07-p.out | head -1); CID=$(grep -i x-correlation-id /tmp/d07-p.cid | awk '{print $2}'); for s in gateway transfers accounts notifications; do echo "$s $(grep -c cid=$CID $DIR/$s.log)"; done
# a request with a wrong key and an id of your own
curl -s -i http://127.0.0.1:20700/accounts/1 -H "X-API-Key: wrong" -H "X-Correlation-ID: my-own-id-1" | tr -d "\r" | grep -i -E "^HTTP|^x-correlation-id"; sleep 0.3; DIR=$(awk '{print $NF}' /tmp/d07-p.out | head -1); grep -h cid=my-own-id-1 $DIR/*.log | cut -c1-160
# stop the stack
kill $(cat /tmp/d07-p.pid); sleep 2; rm -f /tmp/d07-p.pid; echo stopped
: <<'NOTES'
the gateway makes the id and sends it in the header x-correlation-id on every call, every service writes it as cid= on every line
curl -i shows the response headers, the id of the request is in one of them
grep finds the lines in the four log files, sort puts them in time order, the second part counts the lines per service
the request lines are written when a request ends, so the outer request comes last and its ms contains the inner ones
a request with the wrong key never reaches a service but still has an id and two log lines in the gateway log

try_it_out 1: start the stack and create two accounts
    command:
        cd "$SVC"; PYTHONUNBUFFERED=1 nohup python3 tools/localstack.py > /tmp/d07-p.out 2>&1 < /dev/null & echo $! > /tmp/d07-p.pid; for i in $(seq 1 60); do grep -q "stack up" /tmp/d07-p.out 2>/dev/null && break; sleep 0.5; done; cat /tmp/d07-p.out; curl -s -o /dev/null -X POST http://127.0.0.1:20700/accounts -H "X-API-Key: key-made-up-test-value" -H "Content-Type: application/json" -d '{"holder":"Asha","balance_cents":10000}'; curl -s -o /dev/null -X POST http://127.0.0.1:20700/accounts -H "X-API-Key: key-made-up-test-value" -H "Content-Type: application/json" -d '{"holder":"Ben","balance_cents":500}'; echo accounts ready
    output:
        stack up, logs and databases in /tmp/d07-stack-1m01fyxm
        accounts ready

try_it_out 2: send a transfer and keep the id from the response header
    command:
        curl -s -i -X POST http://127.0.0.1:20700/transfers -H "X-API-Key: key-made-up-test-value" -H "Content-Type: application/json" -d '{"from_account_id":1,"to_account_id":2,"amount_cents":2500}' | tr -d "\r" | grep -i -E "^HTTP|^x-correlation-id" | tee /tmp/d07-p.cid; sleep 0.5
    output:
        HTTP/1.1 201 Created
        x-correlation-id: 10674d4a2d69

try_it_out 3: all the lines of that request, in time order
    command:
        DIR=$(awk '{print $NF}' /tmp/d07-p.out | head -1); CID=$(grep -i x-correlation-id /tmp/d07-p.cid | awk '{print $2}'); grep -h "cid=$CID" $DIR/*.log | sort | cut -c1-190
    output:
        15:18:23.318 service=transfers cid=10674d4a2d69 event=transfer_state transfer_id=7b60be8f6b state=PENDING reason=-
        15:18:23.322 service=accounts cid=10674d4a2d69 event=moved kind=debit account=1 amount_cents=2500 transfer_id=7b60be8f6b
        15:18:23.324 service=accounts cid=10674d4a2d69 event=request method=POST path=/accounts/1/debit status=200 ms=2.9
        15:18:23.325 service=transfers cid=10674d4a2d69 event=call target=accounts method=POST path=/accounts/1/debit attempt=1 outcome=ok ms=7
        15:18:23.326 service=transfers cid=10674d4a2d69 event=transfer_state transfer_id=7b60be8f6b state=DEBITED reason=-
        15:18:23.328 service=accounts cid=10674d4a2d69 event=moved kind=credit account=2 amount_cents=2500 transfer_id=7b60be8f6b
        15:18:23.330 service=accounts cid=10674d4a2d69 event=request method=POST path=/accounts/2/credit status=200 ms=2.7
        15:18:23.330 service=transfers cid=10674d4a2d69 event=call target=accounts method=POST path=/accounts/2/credit attempt=1 outcome=ok ms=4
        15:18:23.332 service=transfers cid=10674d4a2d69 event=transfer_state transfer_id=7b60be8f6b state=COMPLETED reason=-
        15:18:23.335 service=notifications cid=10674d4a2d69 event=stored event_id=7b60be8f6b:COMPLETED transfer_id=7b60be8f6b
        15:18:23.336 service=notifications cid=10674d4a2d69 event=request method=POST path=/events status=200 ms=2.6
        15:18:23.337 service=transfers cid=10674d4a2d69 event=call target=notifications method=POST path=/events attempt=1 outcome=ok ms=5
        15:18:23.337 service=transfers cid=10674d4a2d69 event=request method=POST path=/transfers status=201 ms=23.7
        15:18:23.338 service=gateway cid=10674d4a2d69 event=call target=transfers method=POST path=/transfers attempt=1 outcome=ok ms=26
        15:18:23.338 service=gateway cid=10674d4a2d69 event=request method=POST path=/transfers status=201 ms=27.8

try_it_out 4: how many lines each service wrote
    command:
        DIR=$(awk '{print $NF}' /tmp/d07-p.out | head -1); CID=$(grep -i x-correlation-id /tmp/d07-p.cid | awk '{print $2}'); for s in gateway transfers accounts notifications; do echo "$s $(grep -c cid=$CID $DIR/$s.log)"; done
    output:
        gateway 2
        transfers 7
        accounts 4
        notifications 2

try_it_out 5: a request with a wrong key and an id of your own
    command:
        curl -s -i http://127.0.0.1:20700/accounts/1 -H "X-API-Key: wrong" -H "X-Correlation-ID: my-own-id-1" | tr -d "\r" | grep -i -E "^HTTP|^x-correlation-id"; sleep 0.3; DIR=$(awk '{print $NF}' /tmp/d07-p.out | head -1); grep -h cid=my-own-id-1 $DIR/*.log | cut -c1-160
    output:
        HTTP/1.1 401 Unauthorized
        x-correlation-id: my-own-id-1
        15:18:23.887 service=gateway cid=my-own-id-1 event=rejected reason=bad or missing api key
        15:18:23.887 service=gateway cid=my-own-id-1 event=request method=GET path=/accounts/1 status=401 ms=0.5

try_it_out 6: stop the stack
    command:
        kill $(cat /tmp/d07-p.pid); sleep 2; rm -f /tmp/d07-p.pid; echo stopped
    output:
        stopped
NOTES

#3. repeat a transfer and a debit and see that money moves once.
# start the stack and create two accounts
cd "$SVC"; PYTHONUNBUFFERED=1 nohup python3 tools/localstack.py > /tmp/d07-p.out 2>&1 < /dev/null & echo $! > /tmp/d07-p.pid; for i in $(seq 1 60); do grep -q "stack up" /tmp/d07-p.out 2>/dev/null && break; sleep 0.5; done; cat /tmp/d07-p.out; curl -s -o /dev/null -X POST http://127.0.0.1:20700/accounts -H "X-API-Key: key-made-up-test-value" -H "Content-Type: application/json" -d '{"holder":"Asha","balance_cents":10000}'; curl -s -o /dev/null -X POST http://127.0.0.1:20700/accounts -H "X-API-Key: key-made-up-test-value" -H "Content-Type: application/json" -d '{"holder":"Ben","balance_cents":500}'; echo accounts ready
# the same transfer twice with one key
for i in 1 2; do curl -s -X POST http://127.0.0.1:20700/transfers -H "X-API-Key: key-made-up-test-value" -H "Content-Type: application/json" -H "Idempotency-Key: order-1001" -d '{"from_account_id":1,"to_account_id":2,"amount_cents":1000}'; echo; done
# the balances
curl -s http://127.0.0.1:20700/accounts -H "X-API-Key: key-made-up-test-value"; echo
# the same debit twice straight on the accounts service
for i in 1 2; do curl -s -X POST http://127.0.0.1:20701/accounts/1/debit -H "Content-Type: application/json" -d '{"amount_cents":300,"transfer_id":"t-demo"}'; echo; done
# the lines that prove it
DIR=$(awk '{print $NF}' /tmp/d07-p.out | head -1); grep -h -E "idempotent_replay|kind=debit|replayed" $DIR/transfers.log $DIR/accounts.log | cut -c1-170
# stop the stack
kill $(cat /tmp/d07-p.pid); sleep 2; rm -f /tmp/d07-p.pid; echo stopped
: <<'NOTES'
a client that gets no answer will send the request again, so the receiver must make a repeat harmless
the header Idempotency-Key names one business action, the transfers service stores it with the transfer and answers the repeat with the stored transfer
both answers have the same transfer id and the balances show one movement of 1000 cents
the accounts service has its own protection: the pair transfer_id and kind is unique, so the second debit answers replayed true
port 20701 is the accounts service itself, in a container setup it has no published port and this call would not be possible

try_it_out 1: start the stack and create two accounts
    command:
        cd "$SVC"; PYTHONUNBUFFERED=1 nohup python3 tools/localstack.py > /tmp/d07-p.out 2>&1 < /dev/null & echo $! > /tmp/d07-p.pid; for i in $(seq 1 60); do grep -q "stack up" /tmp/d07-p.out 2>/dev/null && break; sleep 0.5; done; cat /tmp/d07-p.out; curl -s -o /dev/null -X POST http://127.0.0.1:20700/accounts -H "X-API-Key: key-made-up-test-value" -H "Content-Type: application/json" -d '{"holder":"Asha","balance_cents":10000}'; curl -s -o /dev/null -X POST http://127.0.0.1:20700/accounts -H "X-API-Key: key-made-up-test-value" -H "Content-Type: application/json" -d '{"holder":"Ben","balance_cents":500}'; echo accounts ready
    output:
        stack up, logs and databases in /tmp/d07-stack-4ygcdwms
        accounts ready

try_it_out 2: the same transfer twice with one key
    command:
        for i in 1 2; do curl -s -X POST http://127.0.0.1:20700/transfers -H "X-API-Key: key-made-up-test-value" -H "Content-Type: application/json" -H "Idempotency-Key: order-1001" -d '{"from_account_id":1,"to_account_id":2,"amount_cents":1000}'; echo; done
    output:
        {"id":"61762e536e","from_id":1,"to_id":2,"amount_cents":1000,"state":"COMPLETED","reason":null,"correlation_id":"87408eed96b5"}
        {"id":"61762e536e","from_id":1,"to_id":2,"amount_cents":1000,"state":"COMPLETED","reason":null,"correlation_id":"87408eed96b5"}

try_it_out 3: the balances
    command:
        curl -s http://127.0.0.1:20700/accounts -H "X-API-Key: key-made-up-test-value"; echo
    output:
        [{"id":1,"holder":"Asha","balance_cents":9000,"frozen":false},{"id":2,"holder":"Ben","balance_cents":1500,"frozen":false}]

try_it_out 4: the same debit twice straight on the accounts service
    command:
        for i in 1 2; do curl -s -X POST http://127.0.0.1:20701/accounts/1/debit -H "Content-Type: application/json" -d '{"amount_cents":300,"transfer_id":"t-demo"}'; echo; done
    output:
        {"id":1,"holder":"Asha","balance_cents":8700,"frozen":false,"replayed":false}
        {"id":1,"holder":"Asha","balance_cents":8700,"frozen":false,"replayed":true}

try_it_out 5: the lines that prove it
    command:
        DIR=$(awk '{print $NF}' /tmp/d07-p.out | head -1); grep -h -E "idempotent_replay|kind=debit|replayed" $DIR/transfers.log $DIR/accounts.log | cut -c1-170
    output:
        15:18:28.831 service=transfers cid=dc03391f41fd event=idempotent_replay idem_key=order-1001 transfer_id=61762e536e
        15:18:28.799 service=accounts cid=87408eed96b5 event=moved kind=debit account=1 amount_cents=1000 transfer_id=61762e536e
        15:18:28.863 service=accounts cid=dee55282cfbb event=moved kind=debit account=1 amount_cents=300 transfer_id=t-demo
        15:18:28.874 service=accounts cid=86874198fbff event=replayed kind=debit transfer_id=t-demo

try_it_out 6: stop the stack
    command:
        kill $(cat /tmp/d07-p.pid); sleep 2; rm -f /tmp/d07-p.pid; echo stopped
    output:
        stopped
NOTES

#4. freeze an account and watch a half-finished transfer be undone.
# start the stack and create two accounts
cd "$SVC"; PYTHONUNBUFFERED=1 nohup python3 tools/localstack.py > /tmp/d07-p.out 2>&1 < /dev/null & echo $! > /tmp/d07-p.pid; for i in $(seq 1 60); do grep -q "stack up" /tmp/d07-p.out 2>/dev/null && break; sleep 0.5; done; cat /tmp/d07-p.out; curl -s -o /dev/null -X POST http://127.0.0.1:20700/accounts -H "X-API-Key: key-made-up-test-value" -H "Content-Type: application/json" -d '{"holder":"Asha","balance_cents":10000}'; curl -s -o /dev/null -X POST http://127.0.0.1:20700/accounts -H "X-API-Key: key-made-up-test-value" -H "Content-Type: application/json" -d '{"holder":"Ben","balance_cents":500}'; echo accounts ready
# freeze Ben
curl -s -X POST http://127.0.0.1:20700/accounts/2/freeze -H "X-API-Key: key-made-up-test-value"; echo
# send 4000 cents to the frozen account
curl -s -X POST http://127.0.0.1:20700/transfers -H "X-API-Key: key-made-up-test-value" -H "Content-Type: application/json" -d '{"from_account_id":1,"to_account_id":2,"amount_cents":4000}'; echo
# the balances are unchanged
curl -s http://127.0.0.1:20700/accounts -H "X-API-Key: key-made-up-test-value"; echo
# the states in order
DIR=$(awk '{print $NF}' /tmp/d07-p.out | head -1); grep -h -E "transfer_state|kind=" $DIR/transfers.log $DIR/accounts.log | sort | cut -c1-175
# stop the stack
kill $(cat /tmp/d07-p.pid); sleep 2; rm -f /tmp/d07-p.pid; echo stopped
: <<'NOTES'
freezing Ben account means it refuses incoming money, a refund to a frozen account is still allowed
the transfers service debits Asha first, then asks to credit Ben, which is refused with account_frozen
the saga then runs its undo step, a refund, and the state ends as COMPENSATED
the balances after are the same as before, the money left and came back
the log shows the states PENDING, DEBITED, COMPENSATING, COMPENSATED in order, a few milliseconds apart
between the debit and the refund the balance of Asha was lower, a saga has no isolation

try_it_out 1: start the stack and create two accounts
    command:
        cd "$SVC"; PYTHONUNBUFFERED=1 nohup python3 tools/localstack.py > /tmp/d07-p.out 2>&1 < /dev/null & echo $! > /tmp/d07-p.pid; for i in $(seq 1 60); do grep -q "stack up" /tmp/d07-p.out 2>/dev/null && break; sleep 0.5; done; cat /tmp/d07-p.out; curl -s -o /dev/null -X POST http://127.0.0.1:20700/accounts -H "X-API-Key: key-made-up-test-value" -H "Content-Type: application/json" -d '{"holder":"Asha","balance_cents":10000}'; curl -s -o /dev/null -X POST http://127.0.0.1:20700/accounts -H "X-API-Key: key-made-up-test-value" -H "Content-Type: application/json" -d '{"holder":"Ben","balance_cents":500}'; echo accounts ready
    output:
        stack up, logs and databases in /tmp/d07-stack-0mah1u8b
        accounts ready

try_it_out 2: freeze Ben
    command:
        curl -s -X POST http://127.0.0.1:20700/accounts/2/freeze -H "X-API-Key: key-made-up-test-value"; echo
    output:
        {"id":2,"holder":"Ben","balance_cents":500,"frozen":true}

try_it_out 3: send 4000 cents to the frozen account
    command:
        curl -s -X POST http://127.0.0.1:20700/transfers -H "X-API-Key: key-made-up-test-value" -H "Content-Type: application/json" -d '{"from_account_id":1,"to_account_id":2,"amount_cents":4000}'; echo
    output:
        {"id":"a672b6ef12","from_id":1,"to_id":2,"amount_cents":4000,"state":"COMPENSATED","reason":"credit failed: account_frozen","correlation_id":"1a9792bb14f0"}

try_it_out 4: the balances are unchanged
    command:
        curl -s http://127.0.0.1:20700/accounts -H "X-API-Key: key-made-up-test-value"; echo
    output:
        [{"id":1,"holder":"Asha","balance_cents":10000,"frozen":false},{"id":2,"holder":"Ben","balance_cents":500,"frozen":true}]

try_it_out 5: the states in order
    command:
        DIR=$(awk '{print $NF}' /tmp/d07-p.out | head -1); grep -h -E "transfer_state|kind=" $DIR/transfers.log $DIR/accounts.log | sort | cut -c1-175
    output:
        15:18:33.509 service=transfers cid=1a9792bb14f0 event=transfer_state transfer_id=a672b6ef12 state=PENDING reason=-
        15:18:33.513 service=accounts cid=1a9792bb14f0 event=moved kind=debit account=1 amount_cents=4000 transfer_id=a672b6ef12
        15:18:33.517 service=transfers cid=1a9792bb14f0 event=transfer_state transfer_id=a672b6ef12 state=DEBITED reason=-
        15:18:33.522 service=transfers cid=1a9792bb14f0 event=transfer_state transfer_id=a672b6ef12 state=COMPENSATING reason=credit failed: account_frozen
        15:18:33.524 service=accounts cid=1a9792bb14f0 event=moved kind=refund account=1 amount_cents=4000 transfer_id=a672b6ef12
        15:18:33.527 service=transfers cid=1a9792bb14f0 event=transfer_state transfer_id=a672b6ef12 state=COMPENSATED reason=credit failed: account_frozen

try_it_out 6: stop the stack
    command:
        kill $(cat /tmp/d07-p.pid); sleep 2; rm -f /tmp/d07-p.pid; echo stopped
    output:
        stopped
NOTES

#5. kill and freeze the accounts service and see what a caller gets under four policies.
# make sure nothing is listening on the ports
ls /tmp/d07-p.pid 2>/dev/null; curl -s -o /dev/null -w "%{http_code}\n" --max-time 1 http://127.0.0.1:20700/healthz; true
# the service is killed
cd "$SVC" && python3 tools/failure_demo.py kill
# the service is frozen
cd "$SVC" && python3 tools/failure_demo.py freeze
: <<'NOTES'
failure_demo.py starts a fresh stack for each policy, the policy is set on the gateway with environment variables
none means no timeout, timeout means 1 second, retry means 1 second and 2 retries, breaker means open after 3 failures
kill removes the process, the port refuses at once and every policy answers 502 in a few hundredths of a second
freeze stops the process without ending it, nothing answers, this is the dangerous failure
with no timeout the caller waits until it gives up after 6 seconds, with a timeout it gets 504 after about 1 second
retries make the hung case slower, about 3 seconds, the breaker answers 503 in 0.00 seconds after the third failure
no stack of question 1 to 4 may be running, the tool needs the same ports, it takes about a minute

try_it_out 1: make sure nothing is listening on the ports
    command:
        ls /tmp/d07-p.pid 2>/dev/null; curl -s -o /dev/null -w "%{http_code}\n" --max-time 1 http://127.0.0.1:20700/healthz; true
    output:
        000

try_it_out 2: the service is killed
    command:
        cd "$SVC" && python3 tools/failure_demo.py kill
    output:

        === accounts KILLED (the process is gone, the port refuses) ===
        policy none:
          request 1: 502 unreachable                               after  0.01s
        policy timeout:
          request 1: 502 unreachable                               after  0.00s
        policy retry:
          request 1: 502 unreachable                               after  0.36s
        policy breaker:
          request 1: 502 unreachable                               after  0.00s
          request 2: 502 unreachable                               after  0.00s
          request 3: 502 unreachable                               after  0.00s
          request 4: 503 circuit_open                              after  0.00s
          request 5: 503 circuit_open                              after  0.00s
          request 6: 503 circuit_open                              after  0.00s

try_it_out 3: the service is frozen
    command:
        cd "$SVC" && python3 tools/failure_demo.py freeze
    output:

        === accounts FROZEN (the process is alive but answers nothing) ===
        policy none:
          request 1: no answer, the caller gave up after 6s        after  6.01s
        policy timeout:
          request 1: 504 timeout                                   after  1.01s
        policy retry:
          request 1: 504 timeout                                   after  3.17s
        policy breaker:
          request 1: 504 timeout                                   after  1.01s
          request 2: 504 timeout                                   after  1.01s
          request 3: 504 timeout                                   after  1.01s
          request 4: 503 circuit_open                              after  0.00s
          request 5: 503 circuit_open                              after  0.00s
          request 6: 503 circuit_open                              after  0.00s
NOTES

#6. watch a circuit breaker trip and then recover by itself.
# freeze, trip, wake, recover
cd "$SVC" && python3 tools/failure_demo.py recover
: <<'NOTES'
the tool freezes accounts, sends five requests, wakes accounts, waits 5 seconds and sends two more
requests 1 to 3 time out after about 1 second, the third failure opens the circuit
requests 4 and 5 are refused with 503 in about 0.00 seconds, the network is not used
after the pause one trial request is allowed, it works and the circuit closes
the three log lines of the gateway show closed to open, open to half_open and half_open to closed
the whole run takes about 20 seconds

try_it_out 1: freeze, trip, wake, recover
    command:
        cd "$SVC" && python3 tools/failure_demo.py recover
    output:

        === breaker policy: freeze, trip, thaw, recover ===
          frozen, request 1: 504 timeout                         after  1.01s
          frozen, request 2: 504 timeout                         after  1.01s
          frozen, request 3: 504 timeout                         after  1.01s
          frozen, request 4: 503 circuit_open                    after  0.00s
          frozen, request 5: 503 circuit_open                    after  0.00s
          accounts thawed, waiting 5 seconds for the circuit to try again
          request 6: 200 ok                              after  0.01s
          request 7: 200 ok                              after  0.01s
          breaker lines in the gateway log:
            15:19:15.396 service=gateway cid=eebdd6d33fe8 event=breaker target=accounts state=closed->open
            15:19:20.607 service=gateway cid=7d4e1c415ae7 event=breaker target=accounts state=open->half_open
            15:19:20.612 service=gateway cid=7d4e1c415ae7 event=breaker target=accounts state=half_open->closed
NOTES

#7. crash the transfers service between the two steps of a transfer, then recover.
# crash and recover
cd "$SVC" && python3 tools/saga_crash_demo.py
: <<'NOTES'
the tool restarts transfers with CRASH_AFTER_DEBIT=1, a switch that ends the process right after the debit, like a power cut
the caller gets 502, and 2500 cents have left Asha and are in nobody account
the record in the transfers own database survived the crash, in the state DEBITED
after a normal restart the recover endpoint finds it and credits Ben, the state becomes COMPLETED with the reason recovered
calling recover again changes nothing, every step it repeats is safe to repeat
nobody calls recover by itself in this code, in a real system a scheduled job would

try_it_out 1: crash and recover
    command:
        cd "$SVC" && python3 tools/saga_crash_demo.py
    output:
        balances before            : {'Asha': 10000, 'Ben': 500}
        --- restart transfers with CRASH_AFTER_DEBIT=1 (it will exit right after the debit) ---
        POST /transfers answered   : 502 {'error': 'unreachable', 'service': 'transfers'}
        balances after the crash   : {'Asha': 7500, 'Ben': 500}  <- 2500 cents are in nobody's account
        --- transfers restarted normally; its own database remembered the state ---
        transfer record            : 8d434272a0 DEBITED 2500
        POST /transfers/recover    : 200 {'recovered': [{'id': '8d434272a0', 'now': 'COMPLETED'}]}
        balances after recovery    : {'Asha': 7500, 'Ben': 3000}
        transfer record            : 8d434272a0 COMPLETED recovered
        --- running recover again changes nothing ---
        POST /transfers/recover    : {'recovered': []}
        balances                   : {'Asha': 7500, 'Ben': 3000}
        --- transfers log lines about the crash and the recovery ---
        15:19:24.322 service=transfers cid=d8fea79ffcb3 event=transfer_state transfer_id=8d434272a0 state=PENDING reason=-
        15:19:24.331 service=transfers cid=d8fea79ffcb3 event=transfer_state transfer_id=8d434272a0 state=DEBITED reason=-
        15:19:24.331 service=transfers cid=d8fea79ffcb3 event=crash where=after debit, before credit
        15:19:24.899 service=transfers cid=7b3504eebd25 event=transfer_state transfer_id=8d434272a0 state=COMPLETED reason=recovered
NOTES

#8. build one service as an image and look inside the container.
# make a build folder with the wheels
rm -rf /tmp/d07-p8 && sh "$SVC/tools/make_offline_context.sh" /tmp/d07-p8 "/home/claude/work/series/shared/accounts-ctx/wheels"
# build the accounts image
cd /tmp/d07-p8 && docker build -q -f Dockerfile.offline --build-arg SERVICE=accounts -t d07-p8-accounts:1 . | cut -c1-19
# run it and wait for the health check
docker rm -f d07-p8 >/dev/null 2>&1; docker run -d --name d07-p8 -p 127.0.0.1:20704:8000 d07-p8-accounts:1 >/dev/null; sleep 9; docker ps --filter name=^d07-p8$ --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"
# call it and look inside
curl -s http://127.0.0.1:20704/healthz; echo; docker exec d07-p8 id; docker exec d07-p8 env | grep -E "SERVICE_NAME|DB_PATH" | sort; docker exec d07-p8 ls /data
# clean up
docker rm -f d07-p8 >/dev/null; docker rmi d07-p8-accounts:1 >/dev/null; rm -rf /tmp/d07-p8; echo cleaned
: <<'NOTES'
one dockerfile builds all four services, the build argument SERVICE says which folder goes inside
make_offline_context.sh copies the folder and adds the wheels so that pip needs no internet, on your machine use Dockerfile and skip it
the health check calls /healthz every 5 seconds, docker ps shows healthy after a few passes
id shows the user the service runs as, root here because the file has no USER line, doc 05 shows the fix
the database path comes from the environment and points into /data, where a volume would be mounted
the container is published on 127.0.0.1 only, port 20704 for this question

try_it_out 1: make a build folder with the wheels
    command:
        rm -rf /tmp/d07-p8 && sh "$SVC/tools/make_offline_context.sh" /tmp/d07-p8 "/home/claude/work/series/shared/accounts-ctx/wheels"
    output:
        context ready in /tmp/d07-p8

try_it_out 2: build the accounts image
    command:
        cd /tmp/d07-p8 && docker build -q -f Dockerfile.offline --build-arg SERVICE=accounts -t d07-p8-accounts:1 . | cut -c1-19
    output:
        sha256:7e1d563e4204

try_it_out 3: run it and wait for the health check
    command:
        docker rm -f d07-p8 >/dev/null 2>&1; docker run -d --name d07-p8 -p 127.0.0.1:20704:8000 d07-p8-accounts:1 >/dev/null; sleep 9; docker ps --filter name=^d07-p8$ --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"
    output:
        NAMES     STATUS                   PORTS
        d07-p8    Up 9 seconds (healthy)   127.0.0.1:20704->8000/tcp

try_it_out 4: call it and look inside
    command:
        curl -s http://127.0.0.1:20704/healthz; echo; docker exec d07-p8 id; docker exec d07-p8 env | grep -E "SERVICE_NAME|DB_PATH" | sort; docker exec d07-p8 ls /data
    output:
        {"status":"ok","service":"accounts"}
        uid=0(root) gid=0(root) groups=0(root)
        DB_PATH=/data/accounts.db
        SERVICE_NAME=accounts
        accounts.db

try_it_out 5: clean up
    command:
        docker rm -f d07-p8 >/dev/null; docker rmi d07-p8-accounts:1 >/dev/null; rm -rf /tmp/d07-p8; echo cleaned
    output:
        cleaned
NOTES
