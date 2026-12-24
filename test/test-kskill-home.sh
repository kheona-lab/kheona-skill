#!/usr/bin/env bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was
# not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Every step that reads KSKILL_HOME comes after the kskill-home step of its own job: a job starts with an empty
# environment, so another job's step does not count (v2.26.1's Python gate failed everywhere on it).
# Usage: test-kskill-home.sh [workflows directory]
set -uo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
ruby -ryaml -e '
  bad = 0; seen = 0
  Dir[File.join(ARGV[0], "*.yml")].sort.each do |f|
    (YAML.load_file(f)["jobs"] || {}).each do |id, job|
      home = false
      (job["steps"] || []).each do |s|
        home ||= s["uses"].to_s.include?("/actions/kskill-home")
        next unless s.to_s.include?("KSKILL_HOME")
        seen += 1
        next if home
        bad += 1; puts "FAIL #{File.basename(f)}: #{id}: \"#{s["name"]}\" reads KSKILL_HOME before the kskill-home step"
      end
    end
  end
  puts "kskill-home: #{seen} steps checked, #{bad} failed"
  exit(bad.zero? && seen.positive? ? 0 : 1)' "${1:-$HERE/.github/workflows}"
