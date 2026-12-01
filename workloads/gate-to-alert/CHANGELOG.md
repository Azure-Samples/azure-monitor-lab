# Changelog

## 1.15.0

- Add a bounded, non-leaking simulation for firmware 3.8 readings without
  temperature. It uses at most two concurrent events per replica, four
  read-only PostgreSQL connections per event, and a 90-second maximum hold;
  connections are always disposed.

## 1.14.2

- Baseline release before the bounded simulation. The exact release tag and
  commit are recorded only after the baseline image has been built and verified.
