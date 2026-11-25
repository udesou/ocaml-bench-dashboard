#!/bin/sh
# Ingestor: the run's dimensions, each config's values and the views to show,
# from ./contract and ./experiment.yml (inferred views when there is none).
set -e
./bin/ingest experiment contract
