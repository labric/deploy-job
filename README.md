# Deploy a Labric job

Deploy a Python script from your repository to Labric. This Action creates a job on first deployment and updates its script on subsequent deployments. Deployment does not run the job.

## Setup

1. Sign in to [Labric](https://platform.labric.co), then open **Settings > API Keys > New**. Create a key with **read and write** scopes. See [Getting an API key](https://docs.labric.co/welcome#getting-an-api-key).
2. In your GitHub repository, open **Settings > Secrets and variables > Actions > New repository secret**. Name the secret `LABRIC_API_KEY` and paste your Labric API key as its value. See [Creating repository secrets](https://docs.github.com/en/actions/how-tos/write-workflows/choose-what-workflows-do/use-secrets#creating-secrets-for-a-repository).

For shared deployments, create the key under a dedicated service user so deployments are attributed to that account. The key's user needs edit access to an existing job to deploy to it, and a job with a trigger runs as that user after a deployment.

## Usage

Create `.github/workflows/deploy.yml` using the workflow below. Replace `path/to/your/script.py` in both `paths` and `script` with the repository-relative path to the Python script you want to deploy. Set `job-name` to the desired job name in Labric and choose a `concurrency.group` unique to that job.

```yaml
name: Deploy Labric job

on:
  push:
    branches: [main]
    paths: [path/to/your/script.py]
  workflow_dispatch:

permissions:
  contents: read

# Serialize deployments for this job within this repository.
concurrency:
  group: labric-your-job
  cancel-in-progress: false

jobs:
  deploy:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: labric/deploy-job@v1
        id: deploy
        with:
          api-key: ${{ secrets.LABRIC_API_KEY }}
          job-name: Your job name
          script: path/to/your/script.py
```

If your script uses third-party packages, declare them in its `dependencies` list using [PEP 723 inline metadata](https://peps.python.org/pep-0723/#script-type). The Action uploads only the selected script; it does not upload `requirements.txt`, `pyproject.toml`, or other files from your repository.

See [hello_numpy.py](examples/hello_numpy.py) for a small script that declares NumPy and prints summary statistics. You can adapt it or deploy your own script using the workflow above.

After a successful deployment, open the job from the link in the GitHub workflow run summary. The job URL also appears in the deployment step's logs.

Use one deployment step per job. The example's `paths` filter controls the whole workflow. Use separate workflows or step conditions when different scripts should deploy independently. Concurrency groups apply within one repository; coordinate separately if multiple repositories deploy the same job.

## Inputs and outputs

| Input | Required | Meaning |
| --- | --- | --- |
| `api-key` | Yes | Labric API key with read and write scopes. |
| `job-name` | Yes | Exact job name within the key's organization. Surrounding whitespace is trimmed. |
| `script` | Yes | Script file path relative to the checked-out repository, or an absolute path. |
| `description` | No | Nonempty text replaces the description. Empty or omitted preserves an existing description; clearing it is not supported. |
| `category` | No | `read_only` or `write`. Empty or omitted preserves the current category. |
| `network-access` | No | `restricted` or `unrestricted`. Empty or omitted preserves the current setting. A new job defaults to `restricted`. |
| `allowed-domains` | No | Domains a restricted job may reach beyond the organization's, separated by commas or newlines, such as `api.example.com, *.example.org`. Replaces the job's list. Empty or omitted preserves it; clearing it is not supported. |
| `sandbox-size` | No | `standard` (2 vCPUs, 2 GiB of memory) or `large` (8 vCPUs, 8 GiB). Empty or omitted preserves the current size. A new job defaults to `standard`. |
| `base-url` | No | Labric API URL, including `/api`. Defaults to `https://platform.labric.co/api`. |

| Output | Meaning | Access in later steps |
| --- | --- | --- |
| `job-id` | ID of the created or updated job. | `${{ steps.deploy.outputs.job-id }}` |
| `job-url` | Link to the job in Labric. | `${{ steps.deploy.outputs.job-url }}` |

The Action finds the job by name and creates it or updates its script and any optional inputs you set. An input you set is applied on every deployment, so it overwrites a change made in Labric. Manage triggers and parameters in Labric. A job the Action creates starts with restricted network access, so a script that calls an external host needs `allowed-domains` or `network-access` set. If an archived job already has the name, the deployment fails until that job is restored or renamed. Updates use Labric's script versioning, including when the uploaded script is unchanged. A failed deployment fails the workflow step.

For staging or a dev slot, set `base-url` to that environment's API URL. HTTP is supported for local development. Job links use the selected environment. A localhost dev slot requires a runner on the development machine; GitHub-hosted runners cannot reach it.

For development and release verification, see [Contributing](CONTRIBUTING.md).
