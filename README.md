# Identifier Lifecycle and Lineage for Ephemeral AI Agent Instances

This is the working area for the individual Internet-Draft
"Identifier Lifecycle and Lineage for Ephemeral AI Agent Instances".

* [Datatracker page](https://datatracker.ietf.org/doc/draft-mishra-wimse-agent-instance-lifecycle/)
* [Current published version (-00)](https://datatracker.ietf.org/doc/html/draft-mishra-wimse-agent-instance-lifecycle-00)

The draft profiles WIMSE workload identifiers for short-lived AI agent
executions. It separates a stable Agent Identifier from per-execution
Agent Instance Identifiers. It also defines issuer-asserted lineage
claims for sub-agents, an instance lifecycle with cascading retirement
and non-reuse rules, a single-runtime invariant covering fork, resume
and migration, and a retirement Security Event Token.

## Contributing

Comments and suggestions are welcome:

* Open an issue, or comment on specific lines in a pull request.
* Discussion on the WIMSE mailing list (wimse@ietf.org) is also
  welcome. Archive: https://mailarchive.ietf.org/arch/browse/wimse/

Contributions are subject to the IETF Note Well
(https://www.ietf.org/about/note-well/). Any contribution to the
IETF, including through this repository, is an IETF Contribution
under BCP 78 and BCP 79.

## Building

The source is `draft-mishra-wimse-agent-instance-lifecycle.md`
([kramdown-rfc](https://github.com/cabo/kramdown-rfc) format).

Requirements:

* Ruby 3.2 or later, and `gem install kramdown-rfc`
* `pip install xml2rfc`, installed in `.venv`
  (`python3 -m venv .venv && .venv/bin/pip install xml2rfc`)

Then:

```sh
make        # produces the .xml, .txt and .html for the current version
make clean
```

The Makefile assumes Homebrew Ruby on macOS. Adjust `RUBY_BIN` and
`GEM_BIN` for other platforms.
