# gha-dispatch Buildkite plugin

After the step's command passes, this plugin starts a GitHub Actions workflow with `workflow_dispatch` and follows the run. If the run fails, the step fails. If the step stops early, the plugin cancels the run.

The main use is npm trusted publishing, which npm does not support from Buildkite. Buildkite builds and uploads the package. A GitHub workflow downloads the package from Buildkite and runs `npm publish`.

## Example

```yaml
steps:
  - label: ":npm: Publish"
    command: ci/scripts/pack.sh # runs npm pack, uploads the .tgz, writes publish-inputs.json
    plugins:
      # Pin to a commit SHA: a later push then changes nothing until you update the pin.
      - PSPDFKit-labs/gha-dispatch#<commit-sha>:
          repository: PSPDFKit/PSPDFKit
          workflow: npm-publish.yml
          inputs:
            package: "@nutrient-sdk/viewer"
            tag: nightly
          inputs-file: publish-inputs.json
```

## Configuration

| Option | Required | Default | Description |
| --- | --- | --- | --- |
| `repository` | yes | | `owner/name` of the repository that holds the workflow. |
| `workflow` | yes | | The workflow's file name. |
| `ref` | no | `master` | The branch the workflow runs on. |
| `inputs` | no | `{}` | Static workflow inputs. |
| `inputs-file` | no | | A JSON object file that the command wrote, for values known only at run time, such as a sha256. It overrides `inputs`. If the command wrote no such file, the plugin starts no workflow, so a command can decide not to publish. |
| `token-env` | no | `GITHUB_ACCESS_TOKEN` | The variable that holds a GitHub token that can start the workflow (Actions write). |
| `timeout` | no | `25` | Minutes to wait for the run. |

The plugin always adds the input `buildkite_job`, which holds the Buildkite job ID. The workflow must declare this input and put it in its `run-name`, so the plugin can find the run it started:

```yaml
on:
  workflow_dispatch:
    inputs:
      buildkite_job: { type: string, required: true }
run-name: "Publish (Buildkite job ${{ inputs.buildkite_job }})"
```

The agent needs `curl` and `jq`.

## Test

```sh
tests/run.sh
```

The test replaces `curl` with a fake GitHub API.
