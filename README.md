# SupaBird Buildkite Plugin

Save a release or build note as a draft in [SupaBird](https://supabird.io), your social media growth agent, or schedule it to your social accounts. It calls the [SupaBird API](https://api.supabird.io/v1/docs) after the step's command succeeds.

By default the note is only **saved as a draft**: you review it in SupaBird and publish it yourself. The plugin has no post-now option.

## Example

```yml
steps:
  - label: ":rocket: Release"
    command: ./release.sh
    plugins:
      - Farid18baku/supabird#v1.0.0:
          text: "We just shipped ${BUILDKITE_TAG}"
```

Take the note from a file that the command writes, and schedule it in your next free posting slot:

```yml
steps:
  - command: ./release.sh # writes release-note.txt
    plugins:
      - Farid18baku/supabird#v1.0.0:
          text-file: release-note.txt
          schedule: true
          networks: [x, linkedin]
```

## API key

You need a SupaBird account. SupaBird is a paid app with a free trial; there is no free plan. Create a key in SupaBird under **Profile → API & Apps** and give it to the step as `SUPABIRD_API_KEY`, for example from [Buildkite secrets](https://buildkite.com/docs/pipelines/security/secrets/buildkite-secrets):

```yml
steps:
  - command: ./release.sh
    secrets:
      - SUPABIRD_API_KEY
    plugins:
      - Farid18baku/supabird#v1.0.0:
          text: "We just shipped ${BUILDKITE_TAG}"
```

Never put the key in `pipeline.yml`. Anyone who holds it can post as you. The plugin reads it from the environment, passes it to `curl` on standard input, and turns shell tracing off so it stays out of the log.

## Configuration

Set exactly one of `text` and `text-file`.

| Option | Type | Default | What it does |
| --- | --- | --- | --- |
| `text` | string | | The note. Buildkite fills in `${...}` variables when the pipeline is uploaded |
| `text-file` | string | | Path of a file that holds the note |
| `api-key-env` | string | `SUPABIRD_API_KEY` | Name of the environment variable that holds the API key (the name, not the key) |
| `schedule` | boolean | `false` | `true` schedules the post instead of saving a draft |
| `scheduled-at` | string | next free slot | ISO 8601 time in the future. Needs `schedule: true` |
| `networks` | array | X | `x`, `linkedin`, `threads`, `bluesky`, `instagram`, `tiktok`, `facebook` or `all` |
| `social-set` | string | default set | Which brand posts. Needed to schedule when your account has several social sets |

## Good to know

- A scheduled post is published on your real accounts at that time, without another review.
- Retrying a job sends the note again, so you can get a second draft or post.
- Scheduling to Instagram needs media, and TikTok needs choices the plugin doesn't ask for. Save those as drafts.
- Limit the step to release builds with `if`, for example `if: build.tag != null`.
- The agent needs `bash`, `curl` and `jq`.

## Data

The plugin sends the note, the networks and the social set name to `api.supabird.io`, with your key. Nothing else. [Privacy](https://supabird.io/privacy) · [Terms](https://supabird.io/terms)

## Developing

```shell
docker compose run --rm lint
docker compose run --rm tests
```

## License

MIT
