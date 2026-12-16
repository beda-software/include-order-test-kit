# `_include` / `_revinclude` Evaluation Order Test Kit

An [Inferno](https://github.com/inferno-framework/inferno-core) test kit that checks
how a FHIR R4 server evaluates `_include` and `_revinclude`, with and without
`:iterate`, when a `_revinclude` already added other resources to the result.

It uses only base FHIR R4 resources and search parameters: `Task` `code`,
`Task` `part-of`, `Task` `focus` and `Consent` `data`. It does not use a
profile, an extension or an IG.

The test kit comes with Docker Compose files for **HAPI FHIR**, **Aidbox**,
the **WSO2 FHIR Server**, the **Microsoft FHIR Server**, **Spark**, **Blaze**,
**Medplum**, the **icanbwell FHIR server**, the **Helios FHIR Server** and the
**LinuxForHealth FHIR Server**, and a preset for each.

## The test data

`lib/include_order_test_kit/fixtures/bundle.json` is a transaction Bundle.
Each entry uses `PUT` with a fixed id, so the suite can load it again without
duplicates. The ids are UUIDs, because some servers accept no other ids. The
suite's messages show each id with the name below.

| Resource | Name | id | Notes |
| -------- | ---- | -- | ----- |
| Patient | Patient | `a96ecb55-85fe-57bd-a36c-230ca942972c` | Synthetic |
| Organization | Organization | `460f843d-4247-5e8b-ae97-796ce6862792` | Synthetic |
| ServiceRequest | ServiceRequest 1 | `7b6e3b88-0295-505e-a988-b606b2884e61` | One order with two tests |
| ServiceRequest | ServiceRequest 2 | `b45fab7a-000e-54b2-b588-751982aea80b` | |
| Task | group Task | `f28d25ba-89ef-598b-854f-392130e61878` | `code` = `urn:repro:task-kind#order-group`. It has **no `focus`** |
| Task | item Task 1 | `c8b75c39-fd71-55dc-98e9-f547df8e3fbe` | `code` = `urn:repro:task-kind#order-item`. `partOf` = group Task. `focus` = ServiceRequest 1 |
| Task | item Task 2 | `c58921f6-4b6d-54e2-8311-02b61f50c27c` | `code` = `urn:repro:task-kind#order-item`. `partOf` = group Task. `focus` = ServiceRequest 2 |
| Consent | Consent | `1dc12247-8d4e-5bee-ae1a-932886af4b44` | `provision.data` = ServiceRequest 1 |

The chain is: group Task ← item Task (`partOf`) → ServiceRequest (`focus`) ← Consent (`provision.data`).

## The tests

| Group | Query | Expected | Required |
| ----- | ----- | -------- | -------- |
| 1. Test data | `POST [base]` with the transaction, then read each resource | 200 | yes |
| 2. Control | **C**: `Task?part-of=Task/f28d25ba-89ef-598b-854f-392130e61878&_include=Task:part-of&_include=Task:focus&_revinclude:iterate=Consent:data:ServiceRequest` | 6 resources, with the Consent | yes |
| 3. Without `:iterate` | **A**: `Task?code=…order-group&_revinclude=Task:part-of&_include=Task:focus&_revinclude:iterate=Consent:data:ServiceRequest` | 3 resources: group Task, 2 item Tasks | yes |
| | **E**: `Task?code=…order-group&_revinclude=Task:part-of&_include:iterate=Task:focus&_revinclude=Consent:data:ServiceRequest` | 5 resources, no Consent | yes |
| 4. Several `:iterate` | **B**: `Task?code=…order-group&_revinclude=Task:part-of&_include:iterate=Task:focus&_revinclude:iterate=Consent:data:ServiceRequest` | 6 resources, with the Consent | yes |
| | **D**: B + `_include:iterate=Consent:patient` | 7 resources, with the Patient | yes |

- **Group 2** does not depend on the evaluation order. If it fails, the server
  does not support a search parameter that the other groups need, and the other
  results do not mean anything.
- **Group 3** checks the FHIR rule: `_include` and `_revinclude` without
  `:iterate` apply only to the matched resources. Query A checks `_include` after
  `_revinclude`. Query E checks `_revinclude` after `_include:iterate`.
- **Group 4** checks that the server repeats all `:iterate` parameters
  together until it finds nothing new. FHIR does not define the order in which
  a server evaluates several `:iterate` parameters; this test kit requires it,
  because otherwise a client cannot get the whole chain in one search.

## Results

Run with this test kit on 2026-12-16. The number in brackets is how many resources the server
returned, followed by the types of the expected resources it left out (**no**)
or of the resources it should not have returned (**extra**). **error** means
the server did not return a searchset. **next page** means the searchset had a
`next` link, so the suite did not check it. **not run** means the server did
not start or the suite stopped before the query.

The **Inferno** GitHub workflow runs the suite against every server here and
writes this table: start it under Actions → Inferno → Run workflow. A server
name links to its job log in the latest run. Aidbox runs only when the
`AIDBOX_LICENSE` repository secret holds an Aidbox license; otherwise its row
keeps its earlier results.

| Server | C | A | E | B | D |
| ------ | - | - | - | - | - |
| [HAPI FHIR 8.6.0](https://github.com/beda-software/include-order-test-kit/actions/runs/49748312898/job/153253244263) (`v8.6.0-1`) | pass (6) | **fail (6, extra ServiceRequest, Consent)** | pass (5) | **fail (5, no Consent)** | **fail (5, no Consent, Patient)** |
| [HAPI FHIR 9.0.0](https://github.com/beda-software/include-order-test-kit/actions/runs/49748312898/job/153253244208) (`v9.0.0-1`) | pass (6) | pass (3) | pass (5) | **fail (5, no Consent)** | **fail (5, no Consent, Patient)** |
| [Aidbox](https://github.com/beda-software/include-order-test-kit/actions/runs/49748312898/job/153253243649) 2610.6, `BOX_FHIR_SEARCH_INCLUDE_CONFORMANT=true` | pass (6) | pass (3) | pass (5) | pass (6) | pass (7) |
| [WSO2 FHIR Server](https://github.com/beda-software/include-order-test-kit/actions/runs/49748312898/job/153253244070) 2.3.0 (`v2.3.0`) | **fail (7, no Consent)** | **fail (5, extra Organization, Patient)** | **fail (3, no ServiceRequest)** | **fail (3, no ServiceRequest)** | **fail (3, no ServiceRequest, Consent, Patient)** |
| [Microsoft FHIR Server](https://github.com/beda-software/include-order-test-kit/actions/runs/49748312898/job/153253244189) 5.3.34 | pass (6) | pass (3) | pass (5) | pass (6) | pass (7) |
| [Spark](https://github.com/beda-software/include-order-test-kit/actions/runs/49748312898/job/153253244128) 3.3.0 (`v3.3.0-r4`) | **error: HTTP 500** | **error: HTTP 500** | **error: HTTP 500** | **error: HTTP 500** | **error: HTTP 500** |
| [Blaze](https://github.com/beda-software/include-order-test-kit/actions/runs/49748312898/job/153253244116) 1.14.0 | pass (6) | pass (3) | pass (5) | pass (6) | pass (7) |
| [Medplum](https://github.com/beda-software/include-order-test-kit/actions/runs/49748312898/job/153253244232) 5.2.20 | pass (6) | pass (3) | pass (5) | pass (6) | pass (7) |
| [icanbwell FHIR server](https://github.com/beda-software/include-order-test-kit/actions/runs/49748312898/job/153253244248) 6.9.141 | **fail: next page** | **fail: next page** | **fail: next page** | **fail: next page** | **fail: next page** |
| [Helios FHIR Server](https://github.com/beda-software/include-order-test-kit/actions/runs/49748312898/job/153253244060) 0.2.13 | pass (6) | pass (3) | pass (5) | pass (6) | pass (7) |
| [LinuxForHealth FHIR Server](https://github.com/beda-software/include-order-test-kit/actions/runs/49748312898/job/153253244177) 5.1.1 | pass (6) | pass (3) | **error: HTTP 400** | **error: HTTP 400** | **error: HTTP 400** |

- HAPI FHIR 8.6.0 applies `_include` to the resources that `_revinclude` added
  (query A). HAPI FHIR 9.0.0 follows the FHIR rule.
- On every HAPI version tested, `_revinclude:iterate` runs before
  `_include:iterate`, one time each, so queries B and D lose the Consent.
- Aidbox repeats all `:iterate` parameters until it finds nothing new, so
  query B is enough to fix query A there. A query that must work on both servers
  should match the item Tasks directly, like query C.
- WSO2 FHIR Server 2.3.0 does not read the value of `_include` or
  `_revinclude`: each one adds every resource that the matches reference (or
  that references the matches), one step deep. `_include=Task:focus` works like
  `_include=*`, so query C also returns the Patient and the Organization, and
  query A returns the group Task's Patient and Organization (not the
  ServiceRequests, as on HAPI FHIR 8.6.0). WSO2 ignores every `_include` or
  `_revinclude` with `:iterate`, so the Consent is never found. WSO2 documents
  both limits in its
  [search docs](https://wso2.github.io/fhir-server/docs/api/search-joins/).
- Spark 3.3.0 returns HTTP 500 for `Consent:data:ServiceRequest` (the form
  with a target type), and every query uses it. With `Consent:data` instead,
  Spark returns the expected resources for queries C (6) and A (3), but only 3
  for E, B and D: it does not apply `_include:iterate` to the resources that
  `_revinclude` added. Spark also sets no `search.mode`, so the suite could
  not tell the matches from the included resources.
- The icanbwell FHIR server 6.9.141 does not support `_include` or
  `_revinclude`: it accepts them and returns only the matches (2 resources for
  query C, 1 for the others), with no `search.mode`. Its CapabilityStatement
  lists no `searchInclude` or `searchRevInclude`. It also adds a `next` link to
  every searchset.
- The LinuxForHealth FHIR Server 5.1.1 rejects `Consent:data:ServiceRequest`
  with HTTP 400 when ServiceRequest is not the searched type (query E) or
  comes only from an `_include:iterate` (queries B and D). In query C the
  ServiceRequests come from a plain `_include`, so the same
  `_revinclude:iterate` works. Query B without the Consent parameter returns
  the expected 5 resources. Its last release is from December 2022.

## Run with Docker

`docker-compose.yml` starts only Inferno. Each FHIR server has its own
compose file, so you start only the servers you want to test:

| Server | Compose file |
| ------ | ------------ |
| HAPI FHIR | `docker-compose.hapi.yml` |
| Aidbox | `docker-compose.aidbox.yml` |
| WSO2 FHIR Server | `docker-compose.wso2.yml` |
| Microsoft FHIR Server | `docker-compose.microsoft.yml` |
| Spark | `docker-compose.spark.yml` |
| Blaze | `docker-compose.blaze.yml` |
| Medplum | `docker-compose.medplum.yml` |
| icanbwell FHIR server | `docker-compose.icanbwell.yml` |
| Helios FHIR Server | `docker-compose.hfs.yml` |
| LinuxForHealth FHIR Server | `docker-compose.linuxforhealth.yml` |

`setup.sh` and `run.sh` take the server names:

```sh
./setup.sh hapi wso2      # pull images, build Inferno, migrate the database
./run.sh hapi wso2        # start Inferno, HAPI FHIR and WSO2 FHIR Server
```

Or call Docker Compose with one `-f` for Inferno and one for each server:

```sh
docker compose -f docker-compose.yml -f docker-compose.hapi.yml -f docker-compose.wso2.yml up -d
```

| Service | From the host | From Inferno (inside compose) |
| ------- | ------------- | ----------------------------- |
| Inferno | http://localhost | |
| HAPI FHIR | http://localhost:8090/fhir | http://hapi:8080/fhir |
| Aidbox | http://localhost:8888/fhir (`root:secret`) | http://aidbox:8080/fhir |
| WSO2 FHIR Server | http://localhost:9090/fhir/r4 | http://wso2:9090/fhir/r4 |
| Microsoft FHIR Server | http://localhost:8091 | http://microsoft:8080 |
| Spark | http://localhost:5555/fhir | http://spark/fhir |
| Blaze | http://localhost:8092/fhir | http://blaze:8080/fhir |
| Medplum | http://localhost:8103/fhir/R4 (see below) | http://medplum:8103/fhir/R4 |
| icanbwell FHIR server | http://localhost:3000/4_0_0 (see below) | http://icanbwell:3000/4_0_0 |
| Helios FHIR Server | http://localhost:8095 | http://hfs:8080 |
| LinuxForHealth FHIR Server | http://localhost:9080/fhir-server/api/v4 (`fhiruser:change-password`) | http://linuxforhealth:9080/fhir-server/api/v4 |

Open http://localhost, choose the test suite, then choose the
**HAPI FHIR (docker compose)**, **Aidbox (docker compose)**,
**WSO2 FHIR Server (docker compose)**,
**Microsoft FHIR Server (docker compose)**, **Spark (docker compose)**,
**Blaze (docker compose)**, **Medplum (docker compose)**,
**icanbwell FHIR server (docker compose)**,
**Helios FHIR Server (docker compose)** or
**LinuxForHealth FHIR Server (docker compose)** preset and run it.

The Microsoft FHIR Server, Spark and Blaze presets do not load the test data.
Load it first with `scripts/load_microsoft_data.rb` (see below).

### Aidbox license

Aidbox needs a license. Use one of these:

- Copy `.env.aidbox.example` to `.env.aidbox` and set `AIDBOX_LICENSE`.
  `.env.aidbox` is in `.gitignore`.
- Or open http://localhost:8888 once and activate Aidbox in the browser.

### Server versions and settings

| Variable | Default | Use |
| -------- | ------- | --- |
| `HAPI_TAG` | `v9.0.0-1` | `hapiproject/hapi` image tag, for example `HAPI_TAG=v8.6.0-1` |
| `AIDBOX_TAG` | `stable` | `healthsamurai/aidboxone` image tag |
| `AIDBOX_INCLUDE_CONFORMANT` | `true` | Aidbox `BOX_FHIR_SEARCH_INCLUDE_CONFORMANT` |
| `WSO2_TAG` | `v2.3.0` | `ghcr.io/wso2/fhir-server` image tag |
| `MICROSOFT_TAG` | `5.3.34` | `mcr.microsoft.com/healthcareapis/r4-fhir-server` image tag |
| `MSSQL_TAG` | `2025-latest` | `mcr.microsoft.com/mssql/server` image tag. It must be SQL Server 2025 or later |
| `SPARK_TAG` | `v3.3.0-r4` | `sparkfhir/spark` and `sparkfhir/mongo` image tag. Use an R4 tag |
| `BLAZE_TAG` | `1.14.0` | `samply/blaze` image tag |
| `MEDPLUM_TAG` | `5.2.20` | `medplum/medplum-server` image tag |
| `ICANBWELL_TAG` | `6.9.141` | `imranq2/node-fhir-server-mongo` image tag (the image the project publishes) |
| `HFS_TAG` | `0.2.13` | `ghcr.io/heliossoftware/hfs` image tag |
| `LINUXFORHEALTH_TAG` | `5.1.1` | `ghcr.io/linuxforhealth/fhir-server` image tag |

```sh
HAPI_TAG=v8.6.0-1 docker compose -f docker-compose.hapi.yml up -d
```

HAPI uses an in-memory database, so it loses the data when it restarts. The
suite loads the data again on each run. WSO2 FHIR Server has no
authentication; it keeps its data in its own PostgreSQL volume. The Helios FHIR
Server has no authentication either; it keeps its data in a SQLite file in a
Docker volume.

The LinuxForHealth FHIR Server image serves only HTTPS, with a self-signed
certificate that Inferno does not accept. The compose file adds plain HTTP on
port 9080 with `config/linuxforhealth/http-endpoint.xml`. The server keeps its
data in an embedded Derby database inside the container, so it loses the data
when the container is recreated; the preset loads it again. Its image is amd64
only, so on Apple silicon it runs under emulation.

Microsoft FHIR Server runs with security disabled and keeps its data in a SQL
Server 2025 volume. Its images are amd64 only, so on Apple silicon they run
under emulation and the first start takes a few minutes. Load the test data
with the script before you run the suite:

```sh
ruby scripts/load_microsoft_data.rb   # default http://localhost:8091
```

Spark keeps its data in a MongoDB volume; its MongoDB image also comes with the
FHIR R4 example resources. Load the test data with the same script:

```sh
ruby scripts/load_microsoft_data.rb http://localhost:5555/fhir
```

Blaze keeps its data in a Docker volume. Load the test data with the same
script:

```sh
ruby scripts/load_microsoft_data.rb http://localhost:8092/fhir
```

### Medplum authentication

Medplum always requires authentication. On first start it creates the admin
user `admin@example.com` (password `medplum_admin`). `scripts/setup_medplum.rb`
signs in as that user, creates a client for the test kit (or finds the one it
created before) and prints the `Authorization` header:

```sh
ruby scripts/setup_medplum.rb   # default http://localhost:8103
```

Enter the header in the Inferno session, or set `MEDPLUM_AUTHORIZATION` to it
before you start Inferno so that the **Medplum (docker compose)** preset fills
it in. With Inferno in Docker Compose, add it to `.env.production` or pass it
to `docker compose`. Medplum keeps its data in a PostgreSQL volume.

### icanbwell FHIR server setup

The compose file starts the server with MongoDB and a Keycloak that issues its
tokens (http://localhost:8094). Kafka, ClickHouse and Redis, which the upstream
compose file also starts, are turned off. The server always requires a token,
has no transaction support and accepts only resources with an owner security
tag. `scripts/setup_icanbwell.rb` gets a token, loads the test data with the
server's `$merge` operation and the tags, and prints the `Authorization`
header:

```sh
ruby scripts/setup_icanbwell.rb
```

The token is valid for 24 hours. Enter the header in the Inferno session, or
set `ICANBWELL_AUTHORIZATION` to it before you start Inferno so that the
**icanbwell FHIR server (docker compose)** preset fills it in. The preset does
not load the test data.

## Run without Docker for Inferno

Start only the background services and the servers, then run Inferno from
source. The presets then use `localhost` URLs from `.env.development`.

```sh
bundle install
bundle exec inferno services start
docker compose -f docker-compose.hapi.yml up -d   # and/or aidbox, wso2, microsoft, spark, blaze, medplum, icanbwell, hfs, linuxforhealth
bundle exec inferno migrate
bundle exec inferno start   # http://localhost:4567
```

## Test another server

Create a session without a preset and enter:

- **FHIR Server Base URL**
- **Authorization header** (optional), for example `Basic <credentials>` or
  `Bearer <token>`
- **Load test data**: *No* if the data is already on the server

## Clean up the test data

```sh
for r in Consent/1dc12247-8d4e-5bee-ae1a-932886af4b44 \
         Task/c8b75c39-fd71-55dc-98e9-f547df8e3fbe Task/c58921f6-4b6d-54e2-8311-02b61f50c27c \
         Task/f28d25ba-89ef-598b-854f-392130e61878 \
         ServiceRequest/7b6e3b88-0295-505e-a988-b606b2884e61 ServiceRequest/b45fab7a-000e-54b2-b588-751982aea80b \
         Organization/460f843d-4247-5e8b-ae97-796ce6862792 Patient/a96ecb55-85fe-57bd-a36c-230ca942972c; do
  curl -s -X DELETE "$BASE/$r"; done
```

Before 2026-12-16 the test data used the ids `repro-patient`, `repro-lab`,
`repro-sr-1`, `repro-sr-2`, `repro-group`, `repro-item-1`, `repro-item-2` and
`repro-consent`. Delete those from a server that keeps its data, or the
searches find two copies.

## Development

```sh
bundle exec rspec
bundle exec rubocop
```

## License

Apache 2.0. See `LICENSE`.
