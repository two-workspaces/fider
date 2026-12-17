# Deploy and Host Fider on Railway

[![Deploy on Railway](https://railway.com/button.svg)](https://railway.com/new/template/feedback-board?referralCode=sLjDXb&utm_medium=integration&utm_source=button&utm_campaign=fider)

[Fider](https://github.com/getfider/fider) is an open-source feedback board. Your users post ideas and feature requests, vote on them and comment, and you reply, merge duplicates, tag them and set a status (planned, started, completed, declined) so everyone can see what is coming. It is a self-hosted alternative to Canny, UserVoice and Productboard portals. This template runs Fider 0.41.0 on Railway with Postgres, the board and its administrator ready on the first boot.

This is a community template, not made or supported by the Fider authors.

## About Hosting Fider

Before deploying, set `ADMIN_EMAIL` to your email. Deploy, wait for the green check, open the Railway domain and click **Sign in**, then enter that email. Fider signs people in with a code or link sent by email, and until you add an email provider that email is written to the Fider service's **Deploy Logs** instead: open them and copy the six-digit code or the `signin/verify` link from the line starting `railway-mail`.

**Why the board is created for you:** a fresh Fider server shows a sign-up page that makes whoever fills it in first the administrator. On a public address that could be a stranger, so this template creates the board and its administrator from your variables before the server starts, and switches that sign-up page off.

**Email for everyone else:** your users sign in by email too, so a public board needs a real email provider. [Mailgun](https://www.mailgun.com)'s HTTP API works on every Railway plan: set `EMAIL_MAILGUN_API`, `EMAIL_MAILGUN_DOMAIN`, `EMAIL_MAILGUN_REGION` (US or EU) and set `EMAIL_NOREPLY` to an address on that domain. On Railway's Pro plan you can use any SMTP server instead (`EMAIL_SMTP_HOST`, `EMAIL_SMTP_PORT`, `EMAIL_SMTP_USERNAME`, `EMAIL_SMTP_PASSWORD`); Railway blocks outbound SMTP on the other plans. You can also let people sign in with Google, GitHub or any OAuth provider under Site Settings > Authentication.

**Your data:** posts, votes, comments, users and uploaded images are all in the Postgres service, on its volume. Redeploys and upgrades keep them.

**Custom domain:** add it under the Fider service's Settings > Networking, then set `BASE_URL=https://feedback.example.com` and redeploy, so links in emails point to it.

**Private boards:** under Site Settings > Privacy you can make the board private (only invited people can see it) or stop new users from signing up.

## Common Use Cases

- A public feature-request board for a SaaS product, where customers vote on what to build next
- A roadmap page that shows what is planned, in progress and done
- An internal ideas board for a team or company
- Collecting feedback from a community, game or open-source project without a paid Canny plan
- Embedding a feedback link in your app and answering requests in one place

## Dependencies for Fider Hosting

- Postgres (included)
- For email to anyone but yourself: a Mailgun account (any plan), or SMTP on Railway's Pro plan

### Deployment Dependencies

- [Fider on GitHub](https://github.com/getfider/fider)
- [Fider documentation](https://docs.fider.io/)
- [Template source](https://github.com/two-workspaces/fider)

### Implementation Details

- **Services:** Fider and Postgres 16 on Railway's private network. Database migrations run on every start.
- **Secrets:** the session secret (`JWT_SECRET`) and the database password are generated per deploy.
- **Never crash-looping on a variable:** if `ADMIN_EMAIL` isn't an email address, `BASE_URL` doesn't start with https://, `JWT_SECRET` is too short, Mailgun is half set up, or Postgres can't be reached, the service shows a page saying what to fix instead of restarting over and over, and the deploy logs say the same.
- **Image:** upstream's official `getfider/fider:v0.42.0`, pinned, plus a small entrypoint and a helper that writes emails to the logs when no provider is set.
- **Memory:** Fider used about 50 MB and Postgres about 70 MB in testing with a few dozen posts, so both fit the smallest plans (tested with a 0.5 GB limit on each).

## Why Deploy Fider on Railway?

Railway is a singular platform to deploy your infrastructure stack. Railway will host your infrastructure so you don't have to deal with configuration, while allowing you to vertically and horizontally scale it.

By deploying Fider on Railway, you are one step closer to supporting a complete full-stack application with minimal burden. Host your servers, databases, AI agents, and more on Railway.
