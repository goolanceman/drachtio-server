# AddressSanitizer debugging

`Dockerfile.asan`, `build-asan.sh`, and `run_asan.sh` build and run the current repository checkout with AddressSanitizer (ASan). They are intended for debugging only, not production deployment.

## What the ASan build changes

- Instruments both C and C++ with `-fsanitize=address`.
- Includes debug symbols and frame pointers.
- Disables tcmalloc so ASan can track allocations.
- Statically links the ASan runtime; the runtime image does not need a separate `libasan` package.
- Uses `NDEBUG`, matching the release build's assertion behavior.
- Supplies the binary version from the command-line version label rather than Git metadata.

The version argument is only a label. The Dockerfile always builds the checkout in the Docker context; it does not select a Git tag or branch.

## Build an image

From the repository root:

```bash
cd /home/movius/dev/cl/drachtio/drachtio-server-src
git submodule update --init --recursive
./build-asan.sh v0.9.15
```

Output image:

```text
148700657535.dkr.ecr.us-west-2.amazonaws.com/drachtio/drachtio-server-fixed:v0.9.15-asan
```

The build script initializes declared submodules when needed. To change build parallelism:

```bash
BUILD_CPUS=4 ./build-asan.sh v0.9.15
```

The script loads the image into the local Docker image store. It does not push it. To publish the image explicitly:

```bash
docker push 148700657535.dkr.ecr.us-west-2.amazonaws.com/drachtio/drachtio-server-fixed:v0.9.15-asan
```

## Start both ASan sipengines

```bash
./run_asan.sh v0.9.15-asan
```

The run script:

1. Verifies that the image exists locally.
2. Removes the existing `sipengine` and `sipengine_clv` containers.
3. Starts both containers with the ASan image and the normal UDP contacts and application ports.
4. Checks that both containers are running and prints their drachtio versions.

Default ASan options:

```text
detect_leaks=0:abort_on_error=1:symbolize=1:fast_unwind_on_fatal=0
```

With these options, a sanitizer finding aborts the process and Docker restarts the container because of `--restart unless-stopped`.

The script does not modify `vib_proxy_app`. If the test requires vib, restart it separately after starting the sipengines. For example:

```bash
cd /home/movius/runtime
./start_vib_app \
  148700657535.dkr.ecr.us-west-2.amazonaws.com/voiceplatform/vib-proxy-application:v1.0.6
sleep 25
```

If the first INVITE receives `488 Not Acceptable Here`, registration may still be incomplete. Wait a few more seconds and rerun the scenario.

### Network overrides

By default, the run script obtains the external IP from EC2 instance metadata and uses it for the SIP contacts. On another host, set it explicitly:

```bash
EXTERNAL_IP=192.0.2.10 LOCAL_SIP_IP=192.0.2.10 \
  ./run_asan.sh v0.9.15-asan
```

- `EXTERNAL_IP`: value passed to drachtio's `--external-ip`.
- `LOCAL_SIP_IP`: address used in the UDP `--contact` values. Defaults to `EXTERNAL_IP`.
- `ASAN_OPTIONS`: overrides the default sanitizer options.

## Reproduce the timer-G issue

Deploy either an ASan image built from the vulnerable checkout or the previously published `v0.9.3-asan` image, then run:

```bash
CARRIER_TAG=vodafone \
  /home/movius/dev/cl/sipp/suite/run_scenarios.sh missing_contact
```

For a fixed checkout, the same scenario is a regression test: it should pass without sanitizer findings or restarts.

The detailed scenario and production-log runbook is at:

```text
/home/movius/dev/cl/sipp/suite/missing_contact/REPRODUCE.md
```

## Check for a sanitizer finding or restart

Capture the logs before recreating the container:

```bash
docker logs sipengine > /tmp/sipengine-asan.log 2>&1
docker logs sipengine_clv > /tmp/sipengine-clv-asan.log 2>&1

grep -n -A75 -B8 'ERROR: AddressSanitizer' /tmp/sipengine-asan.log
grep -n -A75 -B8 'ERROR: AddressSanitizer' /tmp/sipengine-clv-asan.log
```

Check restart counts and startup lines:

```bash
docker inspect -f '{{.Name}} status={{.State.Status}} restarts={{.RestartCount}} started={{.State.StartedAt}}' \
  sipengine sipengine_clv

docker logs sipengine 2>&1 | grep 'Starting drachtio version'
docker logs sipengine_clv 2>&1 | grep 'Starting drachtio version'
```

A sanitizer finding followed by an incremented `RestartCount` and another `Starting drachtio version` line confirms both the invalid memory access and the process restart. A SIPp `PASS` alone does not prove that the process stayed alive.

## Restore the normal release deployment

After saving the ASan evidence, restore the normal images with the existing runtime scripts. For example:

```bash
cd /home/movius/runtime

./start_sipengine \
  148700657535.dkr.ecr.us-west-2.amazonaws.com/drachtio/drachtio-server-fixed:v0.9.14

./start_sipengine_clv \
  148700657535.dkr.ecr.us-west-2.amazonaws.com/drachtio/drachtio-server-fixed:v0.9.14

./start_vib_app \
  148700657535.dkr.ecr.us-west-2.amazonaws.com/voiceplatform/vib-proxy-application:v1.0.6

sleep 25
```

Run the regression scenario once more:

```bash
CARRIER_TAG=vodafone \
  /home/movius/dev/cl/sipp/suite/run_scenarios.sh missing_contact
```
