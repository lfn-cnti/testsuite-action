# CNTi Test Suite GitHub Action

Runs the [CNTi Test Suite](https://github.com/lfn-cnti/testsuite) against your CNF inside a
GitHub Actions job, so every pull request to your Helm chart or manifests is checked against
cloud native best practices.

By default the action creates a 3-node [kind](https://kind.sigs.k8s.io/) cluster, installs the
latest `cnti-testsuite` release (v2.0.0 or newer), deploys your CNF and runs the essential test set (the `cert` task).
It writes a job summary, annotates failed tests, uploads the results and the evidence bundle as an artifact, and the evidence bundle alone as a second one, and
fails the job when the CNF does not meet the objective of the run (for the essential tests: 15 of 19 passed).

## Usage

Helm chart repository — one step is enough:

```yaml
- uses: lfn-cnti/testsuite-action@v1
  with:
    helm_chart_dir: charts/coredns
```

Anything the suite supports (Helm repos, OCI charts, manifests, multiple deployments) via a
[`cnti-testsuite.yaml`](https://github.com/lfn-cnti/testsuite/blob/main/CNTI_TESTSUITE_YAML_USAGE.md):

```yaml
- uses: lfn-cnti/testsuite-action@v1
  with:
    cnf_config: ci/cnti-testsuite.yaml
    tests: workload
    extra_args: --strict
```

Image built in the same job — no registry round trip; load it into the kind cluster and
point the config at it:

```yaml
- uses: docker/build-push-action@v6
  with:
    context: .
    load: true
    tags: ghcr.io/example/my-cnf:ci
- uses: lfn-cnti/testsuite-action@v1
  with:
    cnf_config: ci/cnti-testsuite.yaml       # references ghcr.io/example/my-cnf:ci
    kind_load_images: ghcr.io/example/my-cnf:ci
```

Existing cluster (self-hosted runner with `$KUBECONFIG` set):

```yaml
- uses: lfn-cnti/testsuite-action@v1
  with:
    cnf_config: cnti-testsuite.yaml
    create_kind_cluster: false
```

## Inputs

| Input | Default | Description |
|---|---|---|
| `version` | `latest` | cnti-testsuite release tag, e.g. `v2.0.0` (v2.0.0 or newer; the badge and the evidence need v2.3.0 or newer, and a run that asks for them with an older suite fails) |
| `binary_url` | | URL of a release tarball to install instead of `version`, e.g. a prerelease on a fork, to try a build before its release |
| `attest` | `false` | attest the results file with GitHub artifact attestations, from the default branch and a run that reached a verdict (needs `id-token: write`, `attestations: write`) |
| `evidence_oci_ref` | | chart or image reference in a registry to attach the signed evidence to (cosign attestation, keyless), from the default branch and a run that reached a verdict (needs `id-token: write` and push access) |
| `evidence_oci_token`, `evidence_oci_username` | the job's token, the actor | registry login for `evidence_oci_ref`; the defaults work for ghcr.io with `packages: write` |
| `cnf_config` | | Path to a `cnti-testsuite.yaml`; takes precedence over `helm_chart_dir` |
| `helm_chart_dir` | | Local Helm chart directory; a minimal config is generated |
| `tests` | `cert` | Task to run: `cert` (the essential tests), `workload`, `all`, `static`, a category or a single test |
| `extra_args` | | Extra arguments, e.g. `--strict`, `--poc`, `--skip <test>` |
| `log_level` | | Suite log level (`debug`, `info`, …), exported as `CNTI_TESTSUITE_LOG_LEVEL` |
| `install_timeout` | | Seconds to wait for the CNF during `cnf_install` (`--timeout`) |
| `create_kind_cluster` | `true` | Create a kind cluster; `false` uses `$KUBECONFIG` |
| `kind_config` | | Custom kind config (default: 1 control-plane + 2 workers) |
| `kind_shared_storage` | `true` | Give the kind cluster volumes that follow a pod to another node (see [Storage](#storage)); `false` keeps kind's node-local volumes |
| `kind_version` | | kind version; empty uses the [helm/kind-action](https://github.com/helm/kind-action) default |
| `kind_load_images` | | Local Docker images to load into the kind cluster (whitespace-separated) |
| `fail_on_failure` | `true` | Fail the job when the run exits non-zero |
| `analyze` | `false` | Opt-in AI analysis of the tests that failed or errored, advisory (see [AI analysis](#ai-analysis)) |
| `analyze_provider` | `anthropic` | `anthropic` or `openai-compatible` (any `/chat/completions` server, a self-hosted one included) |
| `analyze_endpoint` | | Base URL of the model's API; required for `openai-compatible`. With a key, `https://` only (plain `http://` only for localhost) |
| `analyze_model` | | The model id |
| `analyze_api_key` | | The API key, from a secret; optional for `openai-compatible` |
| `analyze_include` | `facts` | What the model gets: `facts`, or `logs` (the facts plus the failed tests' debug-log lines and the containers' last lines) |
| `analyze_max_facts_kb` | `48` | The most the facts sent to the model may take, in KB; above it, logs are cut first |
| `analyze_expected` | `false` | Analyze the expected results too |
| `analyze_comment` | `false` | Also post the analysis on the pull request (needs `pull-requests: write`) |
| `expected_results` | | A YAML list of the results you know and accept (`{test, status, reason}`); every test that differs is reported (see [Expected results](#expected-results)) |
| `on_regression` | `warn` | `fail` fails the job on a regression against `expected_results`, after the badge is published |
| `upload_results` | `true` | Upload `cnti/results/` and `cnti/evidence/` as an artifact: every run's full evidence is downloadable from the run page, whether or not a badge or an evidence repository is set; and `cnti/evidence/` alone as a second artifact (`evidence_artifact_name`) |
| `artifact_name` | `cnti-testsuite-results` | Artifact name |
| `evidence_artifact_name` | `cnti-evidence` while `artifact_name` is `cnti-testsuite-results`, otherwise `<artifact_name>-evidence` | Name of a second artifact with the evidence bundle alone, without the logs and diagnostics, from a run that reached a verdict once its statement is complete (otherwise the evidence stays in the results artifact only); must differ from `artifact_name` |
| `badge_branch` | | Publish `cnti-badge.svg`/`.json` to this orphan branch with `GITHUB_TOKEN` (needs `permissions: contents: write`); default branch only (and tags, with `publish_tags`) |
| `badge_name` | | With `badge_branch`: publish to `<badge_name>/` on the branch and keep the rest of it, so several CNFs of one repository share one badge branch (see [Several CNFs in one repository](#several-cnfs-in-one-repository)) |
| `gist_badge_id` | | Optional gist ID for a results badge on another repository |
| `gist_badge_secret` | | Token with `gist` scope |
| `gist_badge_filename` | `cnti_badge.json` | Badge file name in the gist |
| `publish_tags` | `false` | Also publish from runs of a tag, as from the default branch: the badge, the signatures (`attest`, `evidence_oci_ref`) and the bundle (`evidence_repository`); see [Release tags and passing runs only](#release-tags-and-passing-runs-only) |
| `publish_only_on_success` | `false` | Publish only when the run met its objective (exit code `0`); a run that did not keeps its artifacts but publishes and signs nothing |

One of `cnf_config` or `helm_chart_dir` is required.

## Outputs

| Output | Description |
|---|---|
| `status` | `passed`, `failed` or `error` |
| `exit_code` | `0` passed, `1` failed, `2` error, `64` usage error |
| `passed` / `max_passed` | Tests passed / maximum |
| `essential_passed` / `essential_max_passed` | Essential tests passed / maximum |
| `points` / `maximum_points` | Points scored / maximum |
| `criteria` | Pass criterion of the run as compact JSON (e.g. the essential-tests threshold of `cert`); empty when the task has none |
| `results_file` | Path to the results YAML |
| `config_error` | Set when the action refused its inputs before the run: `artifact_names` (`artifact_name` empty, or `evidence_artifact_name` equal to it); empty otherwise |
| `regressions` / `improvements` / `changed` | Comma-separated tests that differ from `expected_results`: failed or errored though expected to pass, skip or be n/a; passed though listed as not passing; any difference |

```yaml
- uses: lfn-cnti/testsuite-action@v1
  id: cnti
  with:
    helm_chart_dir: charts/my-cnf
    fail_on_failure: false
- run: echo "${{ steps.cnti.outputs.essential_passed }} essential tests passed"
```

## Badge

No secrets needed: let the action publish the badge to an orphan branch of the repository
(one commit, replaced on every run of the default branch) and embed it from there:

```yaml
permissions:
  contents: write
# ...
- uses: lfn-cnti/testsuite-action@v1
  with:
    helm_chart_dir: charts/my-cnf
    badge_branch: badges
```

```markdown
![CNTi essential](https://github.com/<owner>/<repo>/raw/badges/cnti-badge.svg)
```

The badge shows the CNTi logo, the test set and the result, e.g. `CNTi essential 16/19` (tests passed / maximum for the task that ran; the `cert` task's set is named `essential`, any other task by its name), green when the run met its objective. It is written by the suite itself (`cnti-testsuite evidence`, v2.3.0 or newer), so every CI system gets the same badge. Pull requests never
touch the badge; only runs on the default branch publish it (and runs of a tag, with `publish_tags`).

### Release tags and passing runs only

What a run publishes (the badge, the signatures and the bundle) is decided once per run, from
its ref and its verdict:

- **The ref:** the default branch publishes. A tag publishes only with `publish_tags: "true"`;
  a tag run has no branch, so it would otherwise publish nothing. A pull request never publishes.
- **The verdict:** a run that met its objective (exit code `0`) publishes, and so, by default, does
  one that did not (`1`), so the badge shows a failing result too. With
  `publish_only_on_success: "true"` only `0` publishes. An errored or aborted run never publishes.

A run that publishes nothing still uploads its artifacts, and its log says why it did not publish.

```yaml
on:
  push:
    tags: ["v*"]          # the release tags that publish
permissions:
  contents: write
  id-token: write
  attestations: write
# ...
- uses: lfn-cnti/testsuite-action@v1
  with:
    helm_chart_dir: charts/my-cnf
    badge_branch: badges
    attest: "true"
    publish_tags: "true"
    publish_only_on_success: "true"
```

Signatures from a tag run carry the tag in the workflow identity
(`…/.github/workflows/<file>@refs/tags/<tag>`), which is what a reader verifies against. The badge
and the bundle's `latest/` copy follow the last run that published, whether it ran on the
default branch or a tag, not the highest release.

### Several CNFs in one repository

Without `badge_name` the branch holds one badge, and every run replaces the branch. When one
repository tests several CNFs (a chart per network function, say), give each its own
`badge_name`: the badge goes to `<badge_name>/` on the shared branch, the other CNFs' badges
stay, and the branch is still a single commit. Jobs that publish at the same time retry, up to
five attempts each; a job that loses every attempt warns and leaves its previous badge in place.

```yaml
strategy:
  matrix:
    cnf: [gnb, du]
steps:
  - uses: lfn-cnti/testsuite-action@v1
    with:
      cnf_config: cnti/${{ matrix.cnf }}/cnti-testsuite.yaml
      badge_branch: badges
      badge_name: ${{ matrix.cnf }}
```

```markdown
![CNTi essential](https://github.com/<owner>/<repo>/raw/badges/gnb/cnti-badge.svg)
```

Use `badge_name` for every CNF that publishes to the branch: a run without it replaces the
whole branch.

### Without write access to the repository

Some projects don't let workflows write to their repository. The gist variant keeps the
workflow at `permissions: contents: read`: the action writes the badge to a public gist
instead, and the README shows it through shields.io: the CNTi symbol in colour on a white
panel, the task and the result. Like the branch badge, only runs that publish update it (the default branch, or a tag with `publish_tags`).

1. Create a public gist with one file, e.g. `cnti_badge.json` containing `{}`, and note its ID.
2. Create a token that can write gists, e.g. a fine-grained personal access token with only
   the account permission **Gists: Read and write**, and store it as a repository secret,
   e.g. `CNTI_BADGE_GIST_TOKEN`. Tokens expire: when it does, the badge stops updating
   until the secret is renewed.

```yaml
permissions:
  contents: read
# ...
- uses: lfn-cnti/testsuite-action@v1
  with:
    helm_chart_dir: charts/my-cnf
    gist_badge_id: <gist id>
    gist_badge_secret: ${{ secrets.CNTI_BADGE_GIST_TOKEN }}
```

```markdown
![CNTi essential](https://img.shields.io/endpoint?url=https://gist.githubusercontent.com/<user>/<gist id>/raw/cnti_badge.json)
```

### From a private repository

A private repository cannot serve its badge from a branch, and a badge alone is not evidence a
reader can act on. With `evidence_repository` the action pushes the whole bundle to a public
repository you own, from runs that publish (the default branch, or a tag with `publish_tags`), with history:

- `cnti-badge.svg` and `cnti-badge.json`: the badge;
- the results file and its JUnit report;
- `cnti-evidence.json`: an in-toto Statement with the Test Result predicate, the results file as
  its subject by digest, and a `cnti` block with the suite version, task, status, score, run
  date, and the names of the files published and withheld;
- `config/`: the `cnti-testsuite.yaml` the CNF was installed from and every values file it names,
  bundled by the suite itself, so a reader sees what was set on top of the chart's defaults;
- any extra files you name in `evidence_files` (a README of the test setup, say), at their paths
  in the workspace; an entry outside the workspace (a symlink to a target outside it too), or one
  that would replace a file of the bundle above, is skipped with a warning.

The bundle comes from the suite's own `cnti-testsuite evidence` (v2.3.0 or newer). Never published: the suite's
logs (they stay in the job's artifact) and any file whose name matches `evidence_exclude`
(`*secret*` and `*credential*` by default); withheld names are listed in the statement. A file in
`evidence_files` is published verbatim: keep credentials in `--set` values from a secret, or in
excluded files.

1. Create a public repository for the evidence, e.g. `<owner>/cnti-evidence`.
2. Create a fine-grained personal access token with **Contents: Read and write** on that one
   repository, and store it as a secret of the private repository, e.g. `CNTI_EVIDENCE_TOKEN`.

```yaml
- uses: lfn-cnti/testsuite-action@v1
  with:
    cnf_config: .github/cnti/cnti-testsuite.yaml
    evidence_repository: <owner>/cnti-evidence
    evidence_token: ${{ secrets.CNTI_EVIDENCE_TOKEN }}
```

Each run lands in `cnti/<cnf name>/<run date>/` of that repository, and `cnti/<cnf name>/latest/`
always holds the badge of the newest run, for the README of the evidence repository or any
public page:

```markdown
![CNTi essential](https://github.com/<owner>/cnti-evidence/raw/main/cnti/<cnf name>/latest/cnti-badge.svg)
```

#### Prove where the evidence came from

With `attest: "true"` the action attests the results file with
[GitHub artifact attestations](https://docs.github.com/en/actions/security-for-github-actions/using-artifact-attestations):
the statement's Test Result predicate, signed with the workflow's identity and stored by GitHub.
As with the badge and the published bundle, only a run that publishes (see
[Release tags and passing runs only](#release-tags-and-passing-runs-only)) is attested, here and in a
registry (`evidence_oci_ref`): an errored or aborted run is not signed, nor, with
`publish_only_on_success`, one that did not meet its objective, and where it would have been (a
ref that publishes, with the evidence written) a notice says why. Verifying fetches the attestation from the
repository that ran the job, so a reader needs read access to it: for a public repository that is
anyone; for a private one, the published bundle alone does not carry the attestation (attach the
evidence to a public chart in a registry with `evidence_oci_ref` for that):

```
gh attestation verify cnti-testsuite-results-<timestamp>.yml \\
  --repo <owner>/<repo> --predicate-type https://in-toto.io/attestation/test-result/v0.1
```

(`--owner <org>` in place of `--repo` accepts any repository of an organisation. The predicate
type is needed: without it `gh` looks for a SLSA build provenance, which this is not. Add
`--format json` to see the signed statement and the workflow that produced it.)

The job needs `permissions: id-token: write` and `attestations: write`; the attestation is
made only from runs that publish, and the statement in the bundle then says
`provenance.method: github-attestation`. If the attestation fails, the bundle is published
unsigned (`provenance.method: none`) and the job goes on. The suite's USAGE describes the
other signing methods (Sigstore keyless, a project key) for CI systems that are not GitHub.

#### Evidence next to the chart

For a chart that lives in a registry, `evidence_oci_ref` attaches the evidence to it: the
statement's predicate, signed with the workflow's identity (Sigstore keyless) and stored as a
cosign attestation of the chart reference, so whoever pulls the chart pulls its evidence from
the same place, the way the suite's own `sbom_available` test reads SBOM attestations.

```yaml
permissions:
  contents: read
  id-token: write
  packages: write      # ghcr.io; another registry needs evidence_oci_token
# ...
- uses: lfn-cnti/testsuite-action@v1
  with:
    cnf_config: .github/cnti/cnti-testsuite.yaml
    evidence_oci_ref: ghcr.io/<owner>/charts/<chart>:<version>
```

A reader verifies and reads it with cosign:

```
cosign verify-attestation --type https://in-toto.io/attestation/test-result/v0.1 \\
  --certificate-identity-regexp '^https://github.com/<owner>/<repo>/' \\
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \\
  ghcr.io/<owner>/charts/<chart>:<version> | jq -r .payload | base64 -d | jq .predicate
```

The reference must exist when the job runs: a chart the run installed from a registry (`registry_url`
in the config), or a run placed after the publish job. Each run adds an attestation (cosign stores
them as OCI referrers of the chart digest), so a chart carries its run history; the current verdict
is the newest by `run_date`:

```
cosign verify-attestation --type https://in-toto.io/attestation/test-result/v0.1 \\
  --certificate-identity-regexp '^https://github.com/<owner>/<repo>/' \\
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \\
  ghcr.io/<owner>/charts/<chart>:<version> \\
  | jq -s 'map(.payload | @base64d | fromjson) | max_by(.predicate.cnti.run_date) | .predicate'
```

A package first pushed by a private
repository is private as well: make it public once (package settings) so that readers without
access can pull the attestation. The statement records the reference in
`provenance.files`, and `provenance.method: sigstore-keyless` with the workflow identity unless
GitHub attestations were made too, which it then keeps. The reference is recorded before anything signs
the statement, so the bundle's statement is the one both signatures cover; if attaching fails,
the reference is taken out again.

## Storage

kind's default StorageClass (`standard`, from local-path-provisioner) keeps each volume on the
node that created it, and the volume's node affinity pins its pod there. When `node_drain`
drains that node, a StatefulSet's pod can never start elsewhere, whatever the CNF does; on a
cluster with network storage the same CNF passes.

So the action mounts one directory on every kind node and switches the provisioner to its
shared mode: volumes have no node affinity, and a drained pod starts on another node with its
data. The StorageClass keeps its name and stays the default, so CNF configurations don't
change. `kind_shared_storage: false` turns this off.

- **Where the data lives:** a Docker volume labelled `org.lfn-cnti.testsuite-action=kind-storage`,
  on the Docker host and readable by root only. On a reused self-hosted runner, the next run of
  the action removes the volumes of earlier runs, provided their kind cluster is gone (the
  cluster the action creates is deleted when the job ends; one left behind keeps its volumes).
- **A `kind_config` of your own** gets the same mount on every node. If it already mounts
  `/var/local-path-provisioner` on any node, the action leaves its storage alone, the
  provisioner included: mount one shared directory there on every node and configure the
  provisioner as shown below.
- **Older kind node images** whose provisioner has no shared mode keep node-local volumes; the
  action says so with a warning.

The shared volumes behave like file storage that every node reaches at once (NFS, CephFS), not
like block storage that attaches to one node at a time: a `ReadWriteOnce` volume can be used on
two nodes together. A Deployment's rolling update with such a volume starts here where block
storage would stop it with a multi-attach error; `node_drain` judges whether pods move, not how
the storage attaches.

With `create_kind_cluster: false` and a kind cluster of your own, the same takes a mount on
every node and three commands after `kind create cluster`:

```yaml
nodes:
  - role: control-plane
    extraMounts: &shared-storage
      - hostPath: /tmp/kind-shared-storage   # one runner directory for all nodes
        containerPath: /var/local-path-provisioner
  - role: worker
    extraMounts: *shared-storage
```

```bash
kubectl -n local-path-storage patch configmap local-path-config --type merge -p \
  '{"data":{"config.json":"{\"nodePathMap\":[],\"sharedFileSystemPath\":\"/var/local-path-provisioner\"}"}}'
kubectl -n local-path-storage rollout restart deployment local-path-provisioner
kubectl -n local-path-storage rollout status deployment local-path-provisioner
```

## Expected results

The badge says whether the essential tests passed, not when something changed while they still
pass: a chart at 16 of 19 that drops to 15, or a test that starts failing while another starts
passing, keeps the same badge. List the results you know and accept in a file in your repository,
and the action tells you when a run differs from it:

```yaml
# .github/cnti/expected.yaml
- test: hostpath_mounts
  status: failed
  reason: /sys/fs/bpf from the node is required by the non-root design
- test: specialized_init_system
  status: failed
  reason: no init in the image yet
```

```yaml
- uses: lfn-cnti/testsuite-action@v1
  with:
    cnf_config: cnti-testsuite.yaml
    expected_results: .github/cnti/expected.yaml
```

A test the file doesn't list is expected to pass. Every test whose result differs from the file is
in the job summary, as a warning, and in the outputs:

- **a regression**: it failed or errored, though expected to pass, be skipped or be n/a;
- **an improvement**: it passed, though listed as not passing. Remove its entry, so the file stays
  the record: a chart fix or a suite upgrade that changes a result updates the file in the same
  pull request;
- **changed**: any difference, those two included (`failed` to `error`, `skipped` to `na`, ...).

Entries for tests the run didn't include are ignored, so one file serves a `cert` run and a
`workload` run. `on_regression: fail` fails the job when there is a regression, after the badge
and the evidence are published: the badge still says what the run scored, and GitHub emails the
workflow's owner about the failed run. The badge itself never changes. A file that can't be read
is a warning, and the results are then not compared.

The suite does the comparison (`cnti-testsuite compare`, so the GitLab component and a local run
read the file the same way): `expected_results` needs cnti-testsuite v2.4.0 or later, the first
release with `compare`. With an older one it is a warning, and nothing is compared.

## AI analysis

When the essential tests don't pass, the job says which tests failed; understanding why takes
reading the results, the events and the logs. With `analyze: true`, the action sends the facts
the suite recorded about the failed tests to a model you choose, and writes its reading of them
to the job summary and to `cnti/analysis.md` in the artifact:

```yaml
permissions:
  contents: read
steps:
  - uses: lfn-cnti/testsuite-action@v1
    with:
      cnf_config: cnti-testsuite.yaml
      analyze: true
      analyze_provider: anthropic
      analyze_model: claude-opus-5-5
      analyze_api_key: ${{ secrets.CNTI_ANALYZE_KEY }}
```

With `openai-compatible`, `analyze_endpoint` points at any server that speaks
`/chat/completions`: a hosted service, or one of your own (Ollama, llama.cpp, vLLM), which needs
no key and is the choice for code whose data must not leave your network. The self-test runs it
against a small model in Ollama on the runner.

Pick the model for the reading, not for the runner: a model of roughly 7B parameters or more, or a
hosted one. A very small model keeps to the answer's format but misreads the facts of a real CNF:
on the adopters' failures, a 1.5B model named tests that were never sent and left out the ones that
were. The analysis flags part of it: a cause whose cited IDs are none of the recorded facts is
marked unsupported, with low confidence, and a test the answer leaves out is named. It does not
check that a cited fact supports the cause, so read the facts each cause cites before acting on it.
The self-test's 1.5B model checks the plumbing only.

- **When:** whenever a test failed or errored, also in a run that met its pass mark (a `cert`
  run at 16 of 19 has three failures worth reading), and only where the key is
  the repository's own: not on pull requests from forks, which get no secrets, and not under
  `pull_request_target`.
- **Who does what:** the suite prepares the request and checks the answer
  (`cnti-testsuite analyze prepare` and `render`, so it needs cnti-testsuite v2.4.0 or later); the
  action sends the request, with your key. The key never enters the suite, whose debug log is in
  the artifact, and the facts, the prompt and the provider formats are the suite's, the same for
  the GitHub Action and the GitLab component.
- **What is sent:** the facts the suite recorded about the run's failed and errored tests (`explain`'s,
  with every fact cited by an id), plus the suite's and its tools' versions, at
  most `analyze_max_facts_kb` (48 KB, some 12,000 tokens, by default). `analyze_include` sets
  how much:
  - `facts` (the default): what each test checks, its result, the impacted resources, the
    remediation, the conditions the suite observed, and the cluster's state when it failed (pods,
    nodes, events, the impacted objects' status and the fragment each finding points to, such as
    the volume behind `spec.template.spec.volumes[0]`).
  - `logs`: the facts, plus the failed tests' lines of the run's debug log and each container's
    last 20 log lines. Log lines are the first thing cut when the 48 KB are exceeded.

  Logs are not the default because they are the workload's own output: not redacted (whatever
  the CNF prints, tokens and subscriber data included), text the workload controls, and large.
  With a model of your own (`openai-compatible` on your network or the runner) the first reason
  doesn't apply, and `logs` is the better choice. Event messages are part of the facts and can
  quote the workload too, a probe's output for example.
- **What comes back:** per test, the likely cause, the facts that support it, a confidence (or
  "insufficient evidence"), and one next step: a chart change, a check of the runner or the
  cluster, or a re-run. Every fact sent carries an id (`T2-R1`: test 2's first impacted
  resource), and the model cites ids, not text: the summary shows the suite's own words for each
  one, an id that isn't one of the facts is left out (and named in the job's log), and a cause
  with no fact left is marked unsupported, with low confidence. The prompt is versioned in the suite. The section names the
  model and says it is advisory; the model's text is shown as plain text, without links or
  images.
- **What it can't do:** the model gets one request with no tools: no files, no shell, no token.
  Text the workload injected into a log can at most make a misleading answer, which is labelled
  advisory. The key goes only to the API call, from a header file, and is masked in the logs.
- **Never part of the verdict:** the analysis doesn't change the exit code, the badge or the
  evidence, and isn't in the evidence bundle or the signed statement. An unreachable endpoint, a
  refusal or an answer that isn't the expected JSON is a warning; the job goes on.
- **Declines:** on Anthropic's API, requests to `claude-fable-5-1`, `claude-opus-5-5`,
  `claude-opus-5` and `claude-sonnet-5-5` opt into server-side fallback (`fallbacks: "default"`):
  a request a safety classifier declines is re-run on the model the API picks, and the summary
  names the model that answered.

### Known failures are not analyzed

A known failure doesn't need a model to explain it on every run. A test that failed or errored
with the status [`expected_results`](#expected-results) lists for it is not sent to the model:
the summary lists it under "Expected results" with your reason. Anything else is analyzed: a test
the file doesn't list, or one with another status than listed (an `error` where `failed` is
expected). When every failure is expected, no model is asked at all. `analyze_expected: true`
analyzes the listed ones too. An entry matches on the test and its status only, so a known
failure that starts failing for a further reason still counts as expected: keep the reasons
current, and set `analyze_expected` when in doubt.

## Requirements

- `ubuntu-latest`, or any Linux x86_64/arm64 runner with Docker (for kind). `yq` is used to
  read the results file and is downloaded automatically when the runner lacks it. Helm is
  installed by the suite's own `setup` when missing.
- A full `cert` run (the essential tests) takes from a few minutes to about an hour depending on the CNF.

## Versioning

Use `@v1` to follow the latest 1.x release; pin `@v1.x.y` for reproducibility. The action
supports cnti-testsuite v2.0.0 and newer and tracks its results-file contract; a new major is released only when that
contract changes incompatibly.

## License

Apache-2.0
