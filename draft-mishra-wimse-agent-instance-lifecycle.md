---
title: "Identifier Lifecycle and Lineage for Ephemeral AI Agent Instances"
abbrev: "Ephemeral Agent Instance Identifiers"
category: std

docname: draft-mishra-wimse-agent-instance-lifecycle-latest
submissiontype: IETF
number:
date: 2026-12-08
consensus: true
v: 3
workgroup: "Workload Identity in Multi System Environments"
keyword:
 - AI agent
 - workload identity
 - WIMSE
 - SPIFFE
 - identifier lifecycle
venue:
  group: "Workload Identity in Multi System Environments"
  type: "Working Group"
  mail: "wimse@ietf.org"
  arch: "https://mailarchive.ietf.org/arch/browse/wimse/"

author:
 -
    fullname: "Anurag Mishra"
    email: "anurag.tech@gmail.com"

normative:
  RFC2119:
  RFC8174:
  RFC3986:
  RFC4086:
  RFC7519:
  RFC8417:
  RFC8693:
  RFC9493:
  WIMSE-ID: I-D.ietf-wimse-identifier
  WIMSE-CREDS: I-D.ietf-wimse-workload-creds

informative:
  RFC3553:
  RFC4648:
  RFC7942:
  RFC8935:
  RFC8936:
  RFC9068:
  AIMS: I-D.ietf-wimse-aims
  WIMSE-ARCH: I-D.ietf-wimse-arch
  AGENT-INSTANCE: I-D.mcguinness-oauth-ai-agent-instance
  SPIFFE:
    title: "Secure Production Identity Framework for Everyone (SPIFFE)"
    target: https://github.com/spiffe/spiffe/blob/main/standards/SPIFFE.md
    author:
      - org: "Cloud Native Computing Foundation"
  SSF:
    title: "OpenID Shared Signals Framework Specification 1.0"
    target: https://openid.net/specs/openid-sharedsignals-framework-1_0.html
    author:
      - org: "OpenID Foundation"

--- abstract

AI agents are frequently instantiated on demand, run for minutes or
hours, spawn sub-agents, and then terminate. The AI Identity Management
System (AIMS) framework requires each agent to have a WIMSE identifier
that remains stable and is never reassigned, but leaves the identifier
namespace and lifecycle to deployments. This document specifies how
Workload Identity in Multi-System Environments (WIMSE) identifiers are
assigned to ephemeral AI agent instances. It distinguishes a stable
Agent Identifier from a per-execution Agent Instance Identifier, defines
issuer-asserted lineage claims for sub-agent instances, defines an
instance lifecycle with an explicit terminal retirement state and
non-reuse rules, specifies the treatment of fork, resume and migration,
and defines a Security Event Token for signaling instance retirement.

--- middle

# Introduction

The AIMS framework {{AIMS}} treats AI agents as workloads and applies
the WIMSE architecture {{WIMSE-ARCH}} to identify, authenticate and
authorize them. AIMS requires that an agent "MUST be assigned exactly
one WIMSE identifier", that the identifier remain stable for the
lifetime of the workload identity, and that a retired identifier not
be reassigned. It explicitly leaves the identifier registry, namespace
and the retention period for retired identifiers as deployment-specific.

The WIMSE workload identifier specification {{WIMSE-ID}} defines the
syntax and comparison rules for workload identifiers but deliberately
does not interpret the path component and does not specify issuance,
rotation or retirement. It permits an identifier to name either a
single workload instance or a logical workload made of many instances.

In practice, AI agents differ from conventional workloads in ways that
make these open points significant:

* A single logical agent (for example, "the expense-report agent") is
  executed many times, often concurrently, on behalf of different
  users and tasks. Each execution has its own runtime state, its own
  conversation context and potentially its own credentials.

* Executions are short-lived and are created dynamically, frequently
  by other agents. The resulting tree of sub-agents is relevant to
  authorization (scope attenuation), to incident response (which
  executions descend from a compromised one) and to audit.

* Executions can be checkpointed, resumed on a different host, or
  forked into parallel copies. Without rules, a single identifier can
  end up held by several live runtimes at once.

* When an execution ends, relying parties holding sessions or cached
  authorization decisions need to learn that it ended.

Existing work addresses parts of this space. The OAuth 2.0 AI Agent
Instance Profile {{AGENT-INSTANCE}} defines an attester-minted
`agent_instance_id` claim for OAuth token requests and records
delegation through nested `act` claims at token exchange. It does not
define an identifier for the logical agent that instances execute, a
structure for the identifier, lineage at the time an instance is
created, or a retirement state.

This document fills those gaps for WIMSE deployments. Specifically, it:

1. Separates the stable Agent Identifier from the per-execution Agent
   Instance Identifier ({{model}}).
2. Gives generation and structure requirements for Agent Instance
   Identifiers ({{structure}}).
3. Defines JWT claims carrying the Agent Identifier, lineage and the
   instance lifetime bound ({{claims}}).
4. Defines an instance lifecycle, including sub-agent creation, fork,
   resume, migration and retirement ({{lifecycle}}).
5. Defines a Security Event Token for instance retirement
   ({{retirement-event}}).
6. Specifies relying party processing rules ({{rp}}).

This document does not define a new authentication protocol or a new
credential format. It profiles existing WIMSE identifiers and
credentials {{WIMSE-CREDS}} and is intended to be used within the AIMS
framework.

# Conventions and Definitions

{::boilerplate bcp14-tagged}

This document uses the terms "Agent", "Tool", "Mission" and "Agent
Identity Management System" as defined in {{AIMS}}, and "Workload",
"Workload Identifier" and "Trust Domain" as defined in {{WIMSE-ID}}.
The term "Workload Identity Token (WIT)" is used as defined in
{{WIMSE-CREDS}}.

Agent Definition:
: The configuration from which agent executions are created, such as
  instructions, model selection, tool bindings and policy. An Agent
  Definition can change over time while remaining, in the judgment of
  its operator, the same logical agent.

Agent Identifier:
: A WIMSE identifier {{WIMSE-ID}} that names an Agent Definition. It is
  long-lived and is shared by all executions of that Agent Definition.

Agent Instance:
: A single execution of an Agent Definition, from its creation to its
  retirement, with its own runtime state and its own credentials.

Agent Instance Identifier:
: A WIMSE identifier {{WIMSE-ID}} that names exactly one Agent Instance
  for its entire lifecycle.

Instance Issuer:
: The entity that assigns Agent Instance Identifiers and issues
  credentials to Agent Instances within a Trust Domain. This is
  typically the control plane of an agent platform acting as, or
  together with, a WIMSE credential issuer.

Parent Instance:
: An Agent Instance at whose request another Agent Instance (the
  Child Instance or sub-agent) is created.

Root Instance:
: An Agent Instance that has no Parent Instance.

Lineage:
: The chain of Parent Instances from an Agent Instance to its Root
  Instance.

Instance Lifetime Bound:
: The time after which an Agent Instance MUST NOT hold any valid
  credential.

Runtime:
: The execution environment (process, container, sandbox or similar)
  in which an Agent Instance currently runs and which holds the
  private keys bound to its credentials.

# Identifier Model {#model}

## Two Identifier Levels

Deployments conforming to this document use two distinct identifiers
for every agent execution:

* The Agent Identifier names *what* is running. It is stable across
  executions and is the natural subject of policy such as "the
  expense-report agent may call the payments API".

* The Agent Instance Identifier names *which execution* is running. It
  is the subject of the credentials used for authentication, and it is
  the natural subject of audit, revocation and session management.

An Agent Instance Identifier MUST NOT be equal to any Agent Identifier.
An Agent Instance MUST have exactly one Agent Identifier for its
entire lifecycle.

## Relationship to AIMS

AIMS requires that an agent be assigned exactly one WIMSE identifier.
Under this document, the entity that authenticates is the Agent
Instance, and its credential subject is its Agent Instance Identifier.
Each Agent Instance therefore has exactly one WIMSE identifier used for
authentication, satisfying AIMS. The Agent Identifier is conveyed as an
attribute of the instance (see {{claim-agent-id}}) and is never used as
the subject of an authentication credential issued to an instance.

A deployment that does not distinguish executions (for example, a
single long-running agent process) MAY treat that process as one Agent
Instance with a long Instance Lifetime Bound; the rules of this
document still apply.

## Trust Domains

The Agent Instance Identifier MUST belong to a Trust Domain for which
the Instance Issuer is authorized to issue identifiers. The Agent
Identifier SHOULD belong to the same Trust Domain. An Agent Identifier
from a different Trust Domain (for example, an Agent Definition
published by a third party) MAY be used; relying parties MUST NOT
assume that the Instance Issuer is authoritative for that Trust
Domain.

# Identifier Structure {#structure}

## Agent Identifier

The path of an Agent Identifier is deployment-specific, consistent
with {{WIMSE-ID}}; with {{SPIFFE}} identifiers it is the SPIFFE ID
path. Agent Identifiers SHOULD be human-meaningful to
operators, for example:

~~~
spiffe://example.com/agents/expense-report
~~~

## Agent Instance Identifier

Every Agent Instance Identifier MUST contain an instance token in its
final path segment. The instance token:

* MUST contain at least 128 bits of entropy generated by a
  cryptographically secure random number generator {{RFC4086}};

* MUST be encoded using only characters from the unreserved set of
  {{RFC3986}}; base64url without padding {{RFC4648}} (22 characters
  for 128 bits), lowercase base32 without padding, or the canonical
  textual form of a random (version 4) UUID are RECOMMENDED;

* MUST NOT encode the identity of a user, tenant, task content,
  Mission, or any other personal or confidential data; and

* SHOULD NOT encode the creation time with a precision finer than
  needed by the deployment.

An Instance Issuer MAY prefix the instance token with the path of the
Agent Identifier to aid human operators, for example:

~~~
spiffe://example.com/agents/expense-report/i/kq3v7m2xw4hzt5o6pnbcdy3sfe
~~~

Alternatively, an Instance Issuer MAY use an opaque path:

~~~
spiffe://example.com/agent-instance/kq3v7m2xw4hzt5o6pnbcdy3sfe
~~~

The identifier of a Child Instance MUST NOT be formed by appending to
the identifier of its Parent Instance. Lineage is conveyed only by the
claims in {{claims}}. This keeps identifiers bounded in length
regardless of tree depth and avoids implying authority through path
prefixes.

Relying parties MUST NOT derive the Agent Identifier, the Lineage, or
any authorization-relevant attribute from the structure of an Agent
Instance Identifier. Consistent with Section 7.6 of {{WIMSE-ID}},
relying parties MUST NOT use prefix or wildcard matching on Agent
Instance Identifiers to make authorization decisions.

The Instance Issuer, and never the Agent Instance itself, assigns the
Agent Instance Identifier. In particular, neither the Agent Instance
nor any language model it uses can choose, suggest or influence the
value.

# Claims {#claims}

This section defines JWT {{RFC7519}} claims. When an Instance Issuer
issues a WIT {{WIMSE-CREDS}} to an Agent Instance, the `sub` claim
MUST be the Agent Instance Identifier and the WIT MUST include the
`agent_id` and `agent_instance_exp` claims. A WIT issued to a Child
Instance MUST also include the `agent_parent`, `agent_root` and
`agent_depth` claims.

All claims defined here are asserted by the Instance Issuer. Values
supplied by an Agent Instance in a request are not claims under this
document and MUST NOT be copied into credentials without verification
by the Instance Issuer.

## "agent_id" (Agent Identifier) Claim {#claim-agent-id}

The `agent_id` claim is a StringOrURI containing the Agent Identifier
of the Agent Definition that the Agent Instance executes.

## "agent_parent" (Parent Instance) Claim

The `agent_parent` claim is a StringOrURI containing the Agent
Instance Identifier of the Parent Instance. It MUST be absent for a
Root Instance.

## "agent_root" (Root Instance) Claim

The `agent_root` claim is a StringOrURI containing the Agent Instance
Identifier of the Root Instance of the Lineage. It MUST be present
whenever `agent_parent` is present. For a Root Instance it MAY be
present, in which case its value MUST equal the Agent Instance
Identifier of that instance.

## "agent_depth" (Lineage Depth) Claim

The `agent_depth` claim is a non-negative integer giving the number of
Parent Instances in the Lineage. A Root Instance has depth 0, its
children have depth 1, and so on. It MUST be present whenever
`agent_parent` is present.

## "agent_instance_exp" (Instance Lifetime Bound) Claim

The `agent_instance_exp` claim is a NumericDate {{RFC7519}} giving the
Instance Lifetime Bound. The `exp` claim of any credential issued to
the Agent Instance MUST NOT be later than `agent_instance_exp`.

## Use in OAuth Access Tokens

When an authorization server issues an access token {{RFC9068}} in
which an Agent Instance is the authenticated client or the actor, the
authorization server SHOULD convey the Agent Instance Identifier and
the claims in this section as follows:

* If the Agent Instance is represented in an `act` claim {{RFC8693}},
  the `sub` member of that `act` object MUST be the Agent Instance
  Identifier, and `agent_id`, `agent_parent`, `agent_root` and
  `agent_depth` SHOULD be included as members of the same `act`
  object.

* If the Agent Instance is represented as the OAuth client, the
  claims SHOULD be included at the top level of the token.

When used together with {{AGENT-INSTANCE}}, the `agent_instance_id`
claim MUST equal the Agent Instance Identifier defined here.

This document does not change the choice made by AIMS or other
profiles of which claim identifies the agent; it requires only that,
wherever an agent execution is identified, the value is the Agent
Instance Identifier and the Agent Identifier is available alongside.

# Instance Lifecycle {#lifecycle}

## States

An Agent Instance is in exactly one of the following states.

~~~ ascii-art
+---------+ first credential +--------+  suspend  +-----------+
| Pending +----------------->| Active +---------->| Suspended |
+----+----+                  |        |<----------+           |
     |                       +---+----+  resume   +-----+-----+
     |                           |                      |
     |                           | retire               | retire
     |  retire                   v                      |
     |                     +-----------+                |
     +-------------------->|  Retired  |<---------------+
                           +-----------+
                            (terminal)
~~~
{: title="Agent Instance States"}

Pending:
: The Agent Instance Identifier has been assigned but no credential
  has been issued.

Active:
: The Instance Issuer issues and renews credentials for the instance.

Suspended:
: The Instance Issuer does not issue or renew credentials. Existing
  credentials remain valid until they expire unless revoked.
  Suspension is used, for example, while an instance waits for human
  approval or is checkpointed.

Retired:
: Terminal. The identifier never again names a live execution.

The Instance Issuer MUST record each state transition. A transition out
of Retired MUST NOT occur.

## Creation of a Root Instance

When creating a Root Instance, the Instance Issuer:

1. MUST assign a new Agent Instance Identifier according to
   {{structure}};
2. MUST determine the Agent Identifier;
3. MUST set an Instance Lifetime Bound; and
4. SHOULD perform any posture assessment required by AIMS before
   issuing the first credential.

## Creation of a Child Instance (Sub-Agent)

A Parent Instance requests the creation of a Child Instance by
authenticating to the Instance Issuer with its own credential. The
Instance Issuer:

1. MUST verify that the Parent Instance is Active;
2. MUST verify, according to local policy, that the Parent Instance
   is permitted to create instances of the requested Agent Identifier;
3. MUST set `agent_parent` to the Parent Instance's Agent Instance
   Identifier, `agent_root` to the Parent Instance's `agent_root` (or
   to the Parent Instance's own identifier if it is a Root Instance),
   and `agent_depth` to the Parent Instance's depth plus one;
4. MUST reject the request if the resulting `agent_depth` exceeds a
   configured maximum, and SHOULD enforce limits on the number of
   concurrent descendants of a Root Instance; and
5. MUST set the Child Instance's Instance Lifetime Bound to a value no
   later than the Parent Instance's current Instance Lifetime Bound.

The Child Instance MAY have a different Agent Identifier than its
Parent Instance.

Lineage established here records the creation relationship. It is
independent of, and complementary to, delegation recorded in `act`
claims at token exchange {{RFC8693}}: an instance created by one
parent can later act on behalf of a different principal.

## Credential Rotation and Renewal

While an Agent Instance is Active, the Instance Issuer MAY issue new
credentials and the instance MAY rotate its keys any number of times.
The Agent Instance Identifier, Agent Identifier and Lineage claims
MUST NOT change across rotation.

## Extension of the Instance Lifetime Bound

The Instance Issuer MAY extend an Instance Lifetime Bound after
re-evaluating the instance according to local policy. An extension
MUST NOT result in a Child Instance's bound exceeding its Parent
Instance's bound. Extending a Parent Instance's bound does not extend
the bounds of its descendants.

## Single-Runtime Invariant

At any time, at most one Runtime holds private keys bound to valid
credentials for a given Agent Instance Identifier. The rules for fork,
resume and migration below follow from this invariant.

Fork:
: Creating a second, concurrently running copy of an Agent Instance's
  state is the creation of a new Agent Instance. The copy MUST receive
  a new Agent Instance Identifier, and its `agent_parent` MUST be the
  Agent Instance Identifier of the instance it was forked from.

Resume and Migration:
: Continuing an Agent Instance in a new Runtime (for example, after a
  checkpoint restore or a host migration) MAY keep the existing Agent
  Instance Identifier only if the Instance Issuer has determined that
  no earlier Runtime can still use valid credentials for that
  identifier, for example because those credentials have been revoked
  or have expired, or because the earlier Runtime's keys are known to
  be destroyed. The new Runtime MUST use a new key. If the Instance
  Issuer cannot make this determination, it MUST treat the
  continuation as a fork.

An Instance Issuer that detects valid credentials for the same Agent
Instance Identifier in use with two different keys SHOULD retire the
instance and treat the event as a security incident.

## Retirement

An Agent Instance is retired when any of the following occurs:

* the instance completes its task or terminates;
* the Instance Lifetime Bound is reached;
* its Parent Instance is retired;
* the Instance Issuer, an administrator or a policy decision point
  revokes it.

When an Agent Instance is retired, the Instance Issuer:

1. MUST stop issuing and renewing credentials for it;
2. MUST retire all of its descendants;
3. SHOULD revoke any outstanding credentials it can revoke; and
4. SHOULD emit a retirement event ({{retirement-event}}) to
   subscribed relying parties.

Because the Instance Lifetime Bound of each Child Instance is no later
than that of its Parent Instance, the credentials of all descendants
expire no later than those of the Root Instance, even if retirement
events are lost.

## Non-Reuse

An Agent Instance Identifier MUST NOT be assigned to more than one
Agent Instance, ever. The randomness requirement in {{structure}}
makes this achievable without coordination or a registry of past
values.

An Agent Identifier MUST NOT be reassigned to an unrelated Agent
Definition for at least the longest audit retention period of any
relying party known to the operator, and SHOULD NOT be reassigned at
all. Whether a modified Agent Definition remains the same logical
agent, and therefore keeps its Agent Identifier, is an operator
decision.

# Retirement Event {#retirement-event}

This section defines a Security Event Token (SET) {{RFC8417}} event
type that an Instance Issuer uses to tell relying parties that an Agent
Instance has been retired. SETs MAY be delivered using push
{{RFC8935}}, poll {{RFC8936}} or the Shared Signals Framework {{SSF}}.

The event type identifier is:

~~~
urn:ietf:params:wimse:event:agent-instance-retired
~~~

The event payload is a JSON object with the following members:

sub_id:
: REQUIRED. A Subject Identifier {{RFC9493}} of format `uri` whose
  `uri` member is the Agent Instance Identifier.

agent_id:
: REQUIRED. The Agent Identifier of the retired instance.

reason:
: REQUIRED. One of `completed`, `expired`, `parent_retired`,
  `revoked`, or `duplicate_runtime`.

descendants_retired:
: OPTIONAL. A boolean, `true` if the Instance Issuer has also retired
  the descendants of this instance. Since descendants are always
  retired ({{lifecycle}}), Instance Issuers MAY send a single event for
  a subtree instead of one per descendant, setting this to `true`.

The SET `iss` claim MUST identify the Instance Issuer, and the SET
`iat` claim gives the time of retirement.

A relying party that receives a valid retirement event:

* MUST reject subsequent requests authenticated as the retired Agent
  Instance;
* SHOULD terminate long-lived sessions and streams established by
  that instance (see Section 9.3 of {{AIMS}}); and
* if `descendants_retired` is `true`, MUST also apply these rules to
  every Agent Instance whose `agent_root` or Lineage includes the
  retired instance, to the extent that the relying party can
  determine the Lineage.

# Relying Party Processing {#rp}

A relying party authenticating an Agent Instance:

1. MUST validate the credential according to {{WIMSE-CREDS}};
2. MUST reject the credential if the current time is at or after
   `agent_instance_exp`;
3. MUST make policy decisions that concern the logical agent based on
   the `agent_id` claim and not on the structure of the Agent Instance
   Identifier;
4. MAY enforce its own maximum `agent_depth`;
5. MUST NOT accept Lineage or Agent Identifier values presented by an
   Agent Instance other than in issuer-signed credentials or tokens;
   and
6. SHOULD record `sub`, `agent_id`, `agent_parent` and `agent_root` in
   audit records, supplementing the audit requirements of Section 11
   of {{AIMS}}.

# Security Considerations

## Lineage Forgery

Lineage claims are useful for authorization and incident response only
if they cannot be forged. They MUST be asserted solely by the Instance
Issuer as part of instance creation. An agent that claims a different
parent in a request header, in tool-call arguments or in text produced
by a language model MUST be ignored.

## Spawn Amplification

A compromised or misbehaving agent, including one subject to prompt
injection, can attempt to create a large number of sub-agents. The
depth and descendant limits in {{lifecycle}} bound this. Instance
Issuers SHOULD also rate-limit instance creation per Root Instance.

## Prefix-Based Authorization

Authorizing based on identifier prefixes is error-prone (see Section
7.6 of {{WIMSE-ID}}). The structure in {{structure}} is for operator
convenience only; this document requires relying parties to use
claims.

## Identifier Guessing

Instance tokens with 128 bits of entropy cannot practically be guessed.
Knowing an Agent Instance Identifier does not grant any access, since
authentication requires possession of keys bound to a credential, but
unpredictable identifiers limit enumeration and correlation.

## Cloned Runtimes

Copying a Runtime, including its keys, defeats the single-runtime
invariant. Instance Issuers SHOULD bind credentials to keys that are
non-exportable where the platform supports it, SHOULD keep credential
lifetimes short, and SHOULD treat concurrent use of one instance
identifier with different keys as a compromise.

## Lost Retirement Events

SET delivery can fail. The Instance Lifetime Bound, short credential
lifetimes and the requirement that a child's bound not exceed its
parent's together limit the window in which a retired instance's
credentials remain usable.

## Isolation from Language Models

Consistent with Section 8 of {{AIMS}}, keys and credentials of an
Agent Instance MUST NOT be exposed to the language model. Instance
creation requests SHOULD be made by the agent's orchestration code
under policy, not by arbitrary model output.

# Privacy Considerations

The `agent_root` claim allows all requests made by a tree of instances
to be correlated across relying parties. This supports audit but also
enables tracking. When credentials or tokens cross Trust Domain
boundaries, Instance Issuers and authorization servers SHOULD omit
Lineage claims unless the receiving party needs them.

Agent Instance Identifiers MUST NOT contain personal data
({{structure}}). The association between an Agent Instance and the user
on whose behalf it acts belongs in access tokens, under the control of
an authorization server, and not in the identifier.

# Implementation Status

(RFC Editor: please remove this section before publication.)

This section records the status of known implementations of the
protocol defined by this specification at the time of posting of this
Internet-Draft, and is based on a proposal described in {{RFC7942}}.

No implementations are reported yet.

# IANA Considerations

## JSON Web Token Claims Registration

This document requests registration of the following claims in the
"JSON Web Token Claims" registry established by {{RFC7519}}.

| Claim Name | Claim Description | Change Controller | Reference |
|---|---|---|---|
| agent_id | Agent Identifier | IETF | {{claim-agent-id}} of this document |
| agent_parent | Parent Agent Instance Identifier | IETF | {{claims}} of this document |
| agent_root | Root Agent Instance Identifier | IETF | {{claims}} of this document |
| agent_depth | Agent Instance Lineage Depth | IETF | {{claims}} of this document |
| agent_instance_exp | Agent Instance Lifetime Bound | IETF | {{claims}} of this document |

## URN Sub-namespace and Event Type

If not already registered by another WIMSE document, this document
requests registration of the `wimse` sub-namespace in the "IETF URN
Sub-namespace for Registered Protocol Parameter Identifiers" registry
{{RFC3553}}, and requests that IANA establish a registry of WIMSE event
types with the initial entry
`urn:ietf:params:wimse:event:agent-instance-retired`, referencing
{{retirement-event}} of this document.

--- back

# Examples

The examples use the opaque form of Agent Instance Identifier
({{structure}}) with base64url instance tokens to keep lines short.

## WIT for a Root Instance {#example-root}

~~~ json
{
  "iss": "https://issuer.example.com",
  "sub": "spiffe://example.com/i/Kq3v7M2xW4hZt5O6pNbCdQ",
  "iat": 1796900000,
  "exp": 1796900600,
  "jti": "x-3fb1c2",
  "agent_id": "spiffe://example.com/agents/trip-planner",
  "agent_instance_exp": 1796903600,
  "cnf": {
    "jwk": {
      "kty": "OKP",
      "crv": "Ed25519",
      "x": "11qYAYKxCrfVS_7TyWQHOg7hcvPapiMlrwIaaPcHURo"
    }
  }
}
~~~

## WIT for a Child Instance {#example-child}

The trip-planner instance creates a flight-search sub-agent. The child's
Instance Lifetime Bound is earlier than its parent's.

~~~ json
{
  "iss": "https://issuer.example.com",
  "sub": "spiffe://example.com/i/7dZmFa4q6TvY3nWbE5hXrA",
  "iat": 1796900120,
  "exp": 1796900720,
  "jti": "x-9a0e71",
  "agent_id": "spiffe://example.com/agents/flight-search",
  "agent_parent": "spiffe://example.com/i/Kq3v7M2xW4hZt5O6pNbCdQ",
  "agent_root": "spiffe://example.com/i/Kq3v7M2xW4hZt5O6pNbCdQ",
  "agent_depth": 1,
  "agent_instance_exp": 1796902000,
  "cnf": {
    "jwk": {
      "kty": "OKP",
      "crv": "Ed25519",
      "x": "dk2pR4b5Ec1UQ9cqXc6m3q8Xq2b0oZ9ZsWl3yJ7tNfE"
    }
  }
}
~~~

## Access Token with the Instance as Actor

The child instance obtains an access token, through token exchange
{{RFC8693}}, to act on behalf of the user.

~~~ json
{
  "iss": "https://as.example.com",
  "aud": "https://flights.example.net",
  "sub": "user-4711",
  "client_id": "trip-platform",
  "scope": "flights:search",
  "iat": 1796900130,
  "exp": 1796900430,
  "jti": "at-55c9",
  "act": {
    "sub": "spiffe://example.com/i/7dZmFa4q6TvY3nWbE5hXrA",
    "agent_id": "spiffe://example.com/agents/flight-search",
    "agent_parent": "spiffe://example.com/i/Kq3v7M2xW4hZt5O6pNbCdQ",
    "agent_root": "spiffe://example.com/i/Kq3v7M2xW4hZt5O6pNbCdQ",
    "agent_depth": 1
  }
}
~~~

## Retirement Event {#example-retirement}

The root instance finishes its task. The issuer retires it and its
descendants and sends one SET.

~~~ json
{
  "iss": "https://issuer.example.com",
  "jti": "set-a17f",
  "iat": 1796901500,
  "events": {
    "urn:ietf:params:wimse:event:agent-instance-retired": {
      "sub_id": {
        "format": "uri",
        "uri": "spiffe://example.com/i/Kq3v7M2xW4hZt5O6pNbCdQ"
      },
      "agent_id": "spiffe://example.com/agents/trip-planner",
      "reason": "completed",
      "descendants_retired": true
    }
  }
}
~~~

# Comparison with Related Work

(RFC Editor: please remove this section before publication.)

This appendix summarizes how this document relates to {{WIMSE-ID}},
{{AIMS}} and {{AGENT-INSTANCE}}.

Agent vs. instance identity:
: {{WIMSE-ID}} allows an identifier to name either a logical workload
  or an instance but does not link them. {{AIMS}} requires one
  identifier per agent. {{AGENT-INSTANCE}} identifies only instances.
  This document defines both levels and links them with `agent_id`.

Identifier structure:
: {{WIMSE-ID}} does not interpret the path and {{AIMS}} leaves the
  namespace out of scope. This document adds entropy and content
  rules and forbids deriving authority from the path.

Lineage at creation:
: {{AGENT-INSTANCE}} records delegation only through `act` at token
  exchange. This document records the creation relationship in
  `agent_parent`, `agent_root` and `agent_depth`.

Lifetime bound:
: {{AIMS}} requires short-lived credentials. This document adds an
  instance-level bound that children cannot exceed.

Retirement:
: {{AIMS}} describes deprovisioning as stopping renewal. This document
  defines a terminal state, cascading retirement and a SET.

Fork, resume and migration:
: Not addressed elsewhere beyond key rotation. This document defines
  the single-runtime invariant.

Non-reuse:
: {{WIMSE-ID}} says SHOULD NOT, {{AIMS}} says must not with retention
  out of scope, and {{AGENT-INSTANCE}} covers active or audit-relevant
  values. This document forbids reuse of instance identifiers
  entirely and sets a minimum horizon for Agent Identifiers.

# Open Issues

(RFC Editor: please remove this section before publication.)

* Conveying these claims in X.509-based WIMSE credentials.
* Whether the version of an Agent Definition needs its own claim, or
  whether `agent_model` from {{AGENT-INSTANCE}} is enough.
* Lineage across Trust Domains, for example a sub-agent created
  through a federated agent platform.
* Whether some deployments need Child Instances that may outlive
  their Parent Instance (detached sub-agents).
* Whether the retirement event should be defined as a Shared Signals
  Framework or CAEP event instead of a WIMSE-specific URN.
* Interaction with OAuth Transaction Tokens.

# Acknowledgments
{:numbered="false"}

This document builds on the AIMS framework by Pieter Kasselman, Jeff
Lombardo, Yaroslav Rosomakho, Brian Campbell, Nick Steele and Aaron
Parecki, and on the OAuth 2.0 AI Agent Instance Profile by Karl
McGuinness.
