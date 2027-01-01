# canonical message: cloudflare_managed_text

    Code
      rows$message
    Output
      [1] "Lines 1-31 are marked as text that Cloudflare puts above a site's own robots.txt. Cloudflare documents (November 2026) that it adds such text only while \"Enable Bot Preference Sync\" is on, in Security Settings under \"AI Crawler and Agent access policies\". Content-Signal comes from an expired Internet-Draft and no crawler operator documents honoring it; for an AI-training preference use a separate `User-agent: __usage_ai-training` group, not stacked under another User-agent line. The group that names `Google-Extended` on line 22 also applies to GoogleAgent-URLContext, which fetches pages for Gemini's users (inferred from cases observed 2026-11-20, 2026-12-08 and 2026-12-09). Notes on how these lines are written are left out; `per_line = TRUE` gives them."

