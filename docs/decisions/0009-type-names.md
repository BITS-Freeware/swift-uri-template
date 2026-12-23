# 0009: Value, Expression, and Operator Belong to URITemplate

## Context

0.1 has top-level types named `Value`, `Expression`, and `Operator`. Foundation has an `Expression` too, so a file that imports both can't use either without the module's name. `Value` clashes with types that many apps and libraries have.

## Decision

The three types are now inside `URITemplate`: `URITemplate.Value`, `URITemplate.Expression`, and `URITemplate.Operator`. `Value` and `Operator` stay as deprecated aliases until 1.0. `Expression` has none, because the alias would clash as the type did.

## Consequences

Code for 0.1 that names `Expression` must write `URITemplate.Expression`. The compiler names the replacement for the other two.
