# small tools for the networking demos, base is the stand-in for python:3.13-slim
FROM pybase:2
WORKDIR /tools
COPY ifaddr.py lookup.py probe.py hello.py ./
EXPOSE 8080
CMD ["python3", "hello.py"]
