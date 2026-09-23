# Contributing

The Action is defined in `action.yml` and runs `scripts/deploy.sh`. The deployment script requires Bash, curl, and jq. `examples/hello_numpy.py` demonstrates inline Python dependencies.

## Local checks

With Python 3.10 or newer, run the same syntax and schema checks as CI:

```bash
python3 -m pip install check-jsonschema==0.38.1
bash -n scripts/deploy.sh
check-jsonschema --builtin-schema vendor.github-actions action.yml
check-jsonschema --builtin-schema vendor.github-workflows .github/workflows/test.yml
```

These checks validate Bash syntax and the Action and workflow metadata. They do not call Labric or verify deployment behavior.

## Integration verification

Run integration verification from the private `web` repository using the Action revision under review, a disposable job, and a temporary API key for the target environment:

1. Deploy a valid script and confirm a job is created.
2. Change the script and deploy again. Confirm the same job gets a new script version.
3. Deploy a broken dependency block. Confirm the workflow fails with the server's HTTP 400 message and the previous version remains current.

Check that the workflow summary links to the deployed job. Deployment should upload the script without running it. Integration workflow setup and environment credentials are maintained separately in `web`.

## Releases

After review and integration verification, create a versioned release and update the matching major tag, such as `v1`. The README's `@v1` example requires that tag to exist. To list the Action in GitHub Marketplace, select **Publish this Action to the GitHub Marketplace** when creating the public release.
