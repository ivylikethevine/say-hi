# Whole-repo simplify pass

Status: paused. Ticked items are committed, moot (their code is gone), or
decided against (23, 57). Each unticked item names its current sites. No
suite is run from a session, so the closing loop goes to the maintainer.

Decided against, each adding lines: `_hi_tool_versions_tree`, and
`_hi_shared_out` for the header rows, which also keeps a bad first render FAILED
where a rerun would call it FLAKY.

Also decided against: 57 (twin counters fold into `bad`, and a wrong tally in a
lint gate is the worst place to find out), 70's `session_verdict.sh` (Windows-only
paths, verifiable only on a CI round trip).

Behavior stays as it is unless an item says otherwise. No new `eval` or kin, the
bash 3.2 floor holds, a failing case keeps its reason, and nothing adds a fork or
capture on a test's passing path.

Decided against, each changing behavior or losing a pin: 23 (exports all of
`hi.keep` on the hold path); 29's `<on>` field (ten pinned patterns, no runtime
gain); 32's `doctor_row` under `--problems` (`_hi_state_row` writes rows directly,
which would then draw); 40's `setting_value` memo (it would turn reads into
answers); 44's `rm -f settings.sh` in `paths_test.sh` (it removes a file the
fixture wrote).

## Possible bugs

- [x] 1. `hi.sh:308`: a bare `cat` reads stdin when a site settings file exists
      and no tag file does. Guard it on the array's length.
- [x] 2. `scripts/pack.sh:491`: `_hi_ssh_tags_file` recuts and moves `hi.ssh_tags`
      on every lookup when the ssh config has an `Include`; that file is in
      `cache_also`, so the overlay cache stays cold. Replace only on a change.
- [x] 3. `tests/scripts/preview_packages_test.sh:121,307`: assign shared output
      through `_hi_shared_out`.
- [x] 4. `tests/scripts/doctor_target_test.sh:221`: a bare `return 1` gets a reason.
- [x] 5. `tests/common/header_whole_test.sh:504-608`: `vscode` names no scheme,
      the "24-word" case passes `$_HI_TEST_SCHEME48`. Fixed with item 61.

## Shipped: dead code and leftovers

- [x] 6. `hi.sh:1518-1529`: delete the warm subshell, its `wait`, and "warm below"
      at 1511. If a miss's stderr can surface, keep the subshell's redirect in the
      foreground.
- [x] 7. `scripts/pack_stream.sh:290-300`: delete `_hi_overlay_bytes`.
- [x] 8. `scripts/pack.sh:172-174,376,380-381`, `scripts/pack_plugins.sh:97-98`:
      drop `_HI_PLUGIN_GEN` and `_HI_OVERLAY_INDEX_GEN`; reset `_HI_OVERLAY_INDEX=""`
      in the plugin load and test `-z` (a built index holds at least a newline).
- [x] 9. `scripts/configure_menu.sh:326-336`: drop `_hi_menu_rows`, call
      `_hi_menu_row` at 428-429, drop `configure_test.sh:695-702`.
- [x] 10. `common/config.fish:591-595`, `common/zsh.zsh:292`: source the overlay
      with the plain test-and-source shape, delete both comments.
- [x] 11. `load.sh:77-80`: stand-in becomes `return 1`; drop the limit from
      `load_session_test.sh:459`'s expected string.
- [x] 12. `common/targets.sh`: inline `plugin_tables` (161-166) in the
      `--disable-plugin` arm; inline `scratch_dir` (298-304) at 389; one
      `_hi_ns` default at the top of `kube_rows` (471-476); fix the header (19-22).
- [x] 13. `common/header.sh:426-428` (double validation), `:203,230` (unread print
      in `_hi_header_version`, plus `configure_preview.sh:64`, `header_test.sh:288,291`),
      `common/core.sh:757-758` (redundant primes).
- [x] 14. `common/header.sh:854-858`: delete the orphaned comment.
- [x] 15. `scripts/pack_scan.sh:108-109`; `scripts/install.sh:57-59`; one-line
      HI.05 comments at `common/env_prompt.sh:52-54`, `common/git_prompt.sh:13-17`.
- [x] 16. `hi.sh:1895` guard, its test `parse_help_test.sh:602-610,678`; `hi.sh:1041,1047`
      move `handoff=` into the branch; `hi.sh:1216-1218` call `_hi_wire_done`;
      `hi.sh:859` `_hi_out`; `hi.sh:1633-1636,970` `_hi_list_has`;
      `common/keep.sh:491-500` drop `probes`.
- [x] 17. `hi.sh:233-243,910-917`: spell the format literals; fix comments at
      193, 232, 907; drop the test at `remote_test.sh:318-325`.

## Shipped: reuse and duplication

- [x] 18. `scripts/pack_plugins.sh:481-488`: drop `_hi_hook_off`; call
      `_hi_plugin_switched_off` at `pack.sh:288,704` and in the scripts library (`_hi_hr_n`); move its note.
- [x] 19. `common/git_prompt.sh:147-153`, `common/env_prompt.sh:128-141`: tail is
      `_hi_opts_restore`; `_hi_out "${1:-}" "($_hi_out) "`; source `$_HI_CORE` first
      in `env_prompt_test.sh:124`.
- [x] 20. `scripts/doctor_target.sh:15-38`: `arms=("ssh|ssh host||_hi_is_ssh_host"
"${_HI_BACKENDS[@]}")`; `:144-162`: one chain on `_hi_list_has`.
- [x] 21. `scripts/add_package.sh:105-130`: inline at 144 and 164.
- [x] 22. `common/targets.sh:544-554,571-586`: flatten the age check, one cleanup
      in `write_cache`.
- [x] 23. Decided against. `common/keep.sh:358-386`: move the `_hi_mux_here` check below the export
      loop; `_hi_keep_hold_here` reads `$_HI_KEEP_AS`.
- [x] 24. `hi.sh:121-129`, `scripts/pack_stream.sh:305-314`: one `printf -v` after
      the fallback chain.
- [x] 25. `hi.sh:1572-1595`: one early-exit block; hoist the errlog line above 1587.
- [x] 26. `scripts/preview.sh:192-201`: `_hi_colors_names hostname | grep '[*?]' || true`;
      `:281-302,371-374`: keep keys and escapes only, outvar with a prefixed name.
- [x] 27. `common/header.sh:70-85` and the scripts library's copy: `_hi_term_cols` in
      `core.sh`; the tput memo stays in `_hi_draw_width`.
- [x] 28. `scripts/configure.sh:224-229`, `configure_menu.sh:838`: `_hi_list_has
"$vocab"`; `configure_test.sh:173,207-210` use `_hi_is_header_order`.
- [x] 29. Moot: `scripts/configure_menu.sh` is gone.
- [x] 30. `scripts/plugins.sh:98-105`: `--text` arm in `_hi_args`, gated on
      `_HI_TEXT=1`.
- [x] 31. `scripts/doctor.sh:96-101` drop; `:507-523` one `case`; `:423-429` and
      `doctor_target.sh:39,42,47,188,190,197` `_hi_doc_now`.
- [x] 32. Moot: `doctor.sh` was rewritten and uses `_hi_count_lines`;
      `_hi_plugin_word_ok` takes its word list as a required argument.
- [x] 33. `scripts/zshrc.sh:24-28` with `_hi_rc_last_match` moved there;
      `pack_stream.sh:203-212` outvar-only key, `cache_test.sh` follows;
      `pack.sh:237-254` one theme loop.
- [x] 34. `_hi_prompt_fits` for `configure.sh:244-246`, `configure_preview.sh:290-325`;
      `configure.sh:78-84` drop `<off>`; `set_color.sh:21-29` add/remove;
      `_hi_strip_escapes` in `table.sh`, used by `configure_preview.sh:27-32`.
- [x] 35. `common/core.sh:985,1030,1055`, `common/header.sh:554`: `l="${X:+$X;}"` then
      `r="${l%%;*}" l="${l#*;}"`. Not `_hi_ramp_ok`.
- [x] 36. `common/git_prompt.sh:24-41,81`.
- [x] 37. `_hi_prompt_ext <shell>` in `core.sh`, used by `bash.sh:212-221`,
      `zsh.zsh:95-100`, keeping word splitting; drop `bash.sh:80-81`.
- [x] 38. `common/paths.sh:29-31`: export from `tests/test_lib.sh`; update GLOSSARY.
- [x] 39. `common/header.sh:1121-1125`: drop the source-time palette; add it to
      `preview.sh` and suites that call `check_line` directly.
- [x] 40. Moot: `_hi_load_preview_sources`, `config_hub` and `configure_menu.sh`
      are gone.
- [x] 41. `common/config.fish:368-407`: plain statements; rewrite the pins at
      `prompt_test.sh:216,232`.
- [x] 42. `common/targets.sh:533-534`: `set -- $(exec ls -ldn ...)`, test `${3:-}`.

## Tests: cross-suite

- [x] 43. `_hi_prints <want> <cmd...>` in the harness's report helpers; rows for
      `dispatch_test.sh:56-138`, `parse_test.sh:40-46,392-399,470-499`,
      `container_test.sh:174-216`, `payload_overlay_test.sh:18-23,126-141,196-201,637-643`.
- [x] 44. Pre-`$_HI_WORKDIR` cleanups removed; `_hi_ctl_case` runs 14 of
      `cache_test.sh`'s 15 `_hi_ctl_open` cases (the target-split one sets its
      own). The `rm` calls left change a case's state partway through.
- [x] 45. `_hi_refused` in place. The 22 `! out="$(` sites left accept any
      nonzero exit or check more than one phrase, where `_hi_refused` wants
      exit 1, so they stay.
- [x] 46. `_hi_script` for the single-file `printf ... >f` then `chmod +x f`
      pairs. Files made as a group and `chmod`ed together stay, as does
      `keep_test.sh`'s `%q` wrapper.
- [x] 47. Join 57 adjacent `local` pairs in `tests/hi`.

## Tests: per suite

- [x] 48. `doctor_config_test.sh`: `_hi_doc_at <dir> <fn...>`.
- [x] 49. `lib_report_test.sh:339-709`: `_hi_ended`, prefix assignments.
- [x] 50. `core_identity_test.sh:19,205,223,253,302-364`, `core_test.sh:413,462`:
      `_hi_colors_say`, `_hi_tag_is`.
- [ ] 51. Duplicate coverage, keeping the union of values: `_hi_human_bytes` in
      `helpers_test.sh:113-120` and `payload_test.sh:215-225`; `_hi_require`'s
      refusal in `helpers_test.sh:244-249` and `dispatch_test.sh:244-254`; the
      fallback prompt's separator in `prompt_test.sh:134-146`, twice with two
      values.
- [x] 52. `header_check_test.sh`, `header_test.sh:629-653`: one-line form; 249 stays.
- [x] 53. `_hi_config_hi_at`.
- [x] 54. `_hi_deal <n>` in the harness's parallel helpers for `shellcheck_test.sh:184-233`,
      `test_runner.sh:444-453`.
- [x] 55. Delete `test_package_sh_rejects_unknown_arguments`,
      `test_bump_b2_fallback_agrees_with_b2sum`, `test_src_tarball_uses_the_versioned_prefix`,
      `test_package_sh_reads_the_version_from_the_pkgbuild`.
- [ ] 56. An `image` kind on `_hi_ledger` (`tests/lib/workdir.sh`), swept at
      teardown, in place of the per-suite `docker image rm -f` in
      `repo_test.sh:295`, `ssh_test.sh:412`, `ssh_keep_test.sh:839`,
      `install_methods_test.sh:309`, `framework_test.sh:540,542`.
- [x] 57. Decided against. `_hi_lint_fail` bumps `$bad`; `lint_site_links` keeps its per-file count.
- [x] 58. `_hi_in_mkpkg`, and `_hi_artifacts_are` for the check that
      `ARTIFACTS` and `SHA256SUMS` agree.
- [ ] 59. `cache_test.sh`: the overlay and payload caches are each tested for
      the same five behaviors, one case per cache: warm reuse (206, 300), a
      newer source rebuilds (217, 337), the toggle at 0 (165, 346), a
      byte-identical copy (288, 351), the cache or a build (271, 365). One case
      per behavior over both caches.
- [x] 60. `_hi_keep_connect`, `_hi_keep_next_alone` and `_hi_keep_retry_said`.
- [ ] 61. `tests/common`:
  - `_hi_hues_differ` for the adjacent-hue loop at
    `header_whole_test.sh:591-605,611-622,686-691`.
  - One header helper taking the release file, for `_hi_platform_header` and
    `_hi_linux_header` (`header_bare_test.sh:95-103,179-186`).
  - `_hi_nomad_shim` and `_hi_kube_shim` for the `case` shims written out at
    `targets_test.sh:48-66,384-391,416-423,436-443`.
  - `rc_prompt_test.sh`: a loop over the shells for the per-shell
    registrations at 666-667 with 681-684, 686-691 and 767-769; drop
    `test_fish_registers_hi_completion` (362-368), whose command and match
    `test_fish_flag_completion_does_not_also_sweep_targets` (573-580) runs
    and exceeds.
  - `header_test.sh:98,100,634,636`: strip each line once and measure that.
  - `core_test.sh:718-723`: `_hi_shell_agrees` fails with no reason; name
    both shells' answers.
  - `paths_test.sh:304-305,310-311` through `_hi_resolved` (224-229), with
    the exported variable passed in.
  - `header_check_test.sh:322-328`: read the three positions once.
- [x] 62. `tests/scripts`: `$_HI_SETTINGS_SHAPE` read from the harness's
      `lib.sh` in place of a `sed` of the file; `_hi_preview_tree` for every
      tree run of `preview.sh`; `_hi_source_agrees`; the stranger-preset pair
      and the `-n` case folded into one case each; four redundant statements
      gone. Decided against: one `env` line in `rc_test.sh`'s `_hi_rc_probe`,
      which takes either more lines or a `/dev/stdout` redirect.
- [ ] 63. `tests/harness`:
  - `runner_test.sh:402-418,506-511`: four skipping-suite cases, each with a
    fixture and a runner run of its own; share one fixture and one run where
    the tables allow.
  - `runner_test.sh:55-56`: `$(<file)` for `$(cat file)`;
    `runner_test.sh:631-644`: the pair fixtures through `_hi_script`.
  - `runner_ci_test.sh:180,209,257`: one helper for the workflow job-block
    `sed`; `test_coverage_shards_partition_by_cost` (254-263) repeats
    `_hi_shards_cover_group`'s slice loop (202-218) and becomes a call of it;
    `runner_ci_test.sh:278,297`: one helper for the table-entry `grep`.
  - `lib_test.sh:195-213`: the two `PATH=""` report cases run the same
    command, so one case; 113-131, 164-169 and 186-190 are substring checks
    over `_hi_host_report_out`, written as table rows.
- [x] 64. `_hi_lint_cmd` runs `tools_test.sh` and `dialects_test.sh`;
      `_hi_jekyll_excludes` is in `drift_docs_test.sh`.
- [ ] 65. `tests/hi` and `tests/config`:
  - `_HI_MAN` for the `docs/hi.1` path and its `[ -f ]` guard, repeated in
    seven `parse_help_test.sh` cases (155, 206, 242, 274, 305, 337, 401).
  - `alias_fallthrough_test.sh:91-93,174-176`: a loop for the
    nano/emacs/micro trio in each check script; `run_flag_tests` and
    `run_tool_aliases_flag_tests` (446-498) share one combo loop.
  - `keep_test.sh:714-718`: one helper for the thrice-written "one call, no
    retry" check. The `hi.kept.*` removals between steps stay:
    `$XDG_RUNTIME_DIR` is the run's, not the case's (`test_lib.sh:19`).
  - `prompt_test.sh:26-35,87`: `${!name}` in place of two `eval`s, and a
    value-only `_hi_core_values` for 69 and 256-257, which strip the name
    with `sed`.
  - `payload_test.sh:264,297,325,345`: the default payload listed once a
    suite; `_hi_session_tree` (515-526) builds on `_hi_strip_unpack`
    (368-375).
  - Child bashes that source the launcher only to scope variables, as
    prefixed calls in-process where nothing memoized leaks:
    `payload_home_test.sh:443-449,465-470`,
    `payload_scan_test.sh:129-131,413-442`, `payload_overlay_test.sh:466`.
  - Done or gone: `_hi_help_out` covers `--help`; `remote_test.sh`'s two
    stub orders are one loop. The "dead assertions and stranded comments"
    named no sites.
- [ ] 66. `tests/targets` and `tests/packaging`:
  - `_hi_gpg_export_key` for the key exports at `repo_test.sh:68-69` and
    `packaging_test.sh:662-667`.
  - `docker_test.sh:14-58`: one helper for its three cases, which share
    start, exec, remove and flag.
  - `mkdir -p "$ctx"` at `tests/lib/ssh.sh:60` and `framework_test.sh:325`:
    `_hi_sshd_entrypoint`'s `_hi_script` makes the directory.
    `install_methods_test.sh:44` needs its own.
  - `framework_test.sh:183,186`: `editors-release` repeats the editors probe
    after its release check; share the probe.
  - `ssh_wire_test.sh:120-127`: `_hi_wire_claim` and `_hi_wire_claim_human`
    differ only in the function called; one helper taking it.
  - `ssh_test.sh:23,149-174`: one keyed table for the five image-built flags
    (`_HI_DEBIAN_OK`, the `_HI_ALPINE_OK` table, `_HI_BASH32_OK`,
    `_HI_INSTALLED_OK`, `_HI_NESTED_OK`).
  - Done: `_hi_staged_999`, `_hi_wf_steps_missing`, and the version-flag
    case reading the 9.9.9 stage.
- [ ] 67. `update_test.sh:35-61`: build the git fixture once in
      `$_HI_SUITE_WORKDIR` and `cp -R` it per case, in place of an init, a bare
      clone, a clone and a push for each of about 30 cases.
- [ ] 68. Setup:
  - `add_tag_test.sh:20-29`: `_hi_addtag_fixture` builds a scratch tree for
    each of 18 cases; build once and copy per case, as 67.
  - `preview_test.sh:699,702-703`: the packages fixture, `_HI_PKG_PATH` and
    `_hi_collect_once` sit in the shared begin while the packages cases are
    `preview_packages_test.sh`'s; move them there unless a colors or header
    case reads them.
  - `lib_test.sh:715-717`: the three `_hi_wait_quiet` cases join the parallel
    batch at 657-667.
  - `bench_test.sh:149`: the prime repeats `_hi_bench`'s own untimed first
    run (70); delete it.
  - Gone: `doctor_test.sh`'s begin feeds four parts, and
    `configure_test.sh`'s was rewritten.

## CI, packaging, scratch

- [x] 69. `coverage.yml:121-138,617`; `release.yml:952,1007`; `ci.yml:101,131`, workflow-level
      `_HI_RUN_DEADLINE`.
- [x] 70. `setup-shells` goes through `setup-backends` with `backends: none`;
      the `session_verdict.sh` half was decided against.
- [x] 71. `windows-client.yml`, `ci.yml`, `coverage.yml` and the docs plugin
      are done. `platform_badges.sh:94` reads as it did when noted and holds
      nothing to cut: `--method GET` keeps `-f` from posting, and the
      per-name filter is the script's stated reason to exist.
- [x] 72. `setup-tool`'s unused overrides: a shared file, so it goes on the shared CI
      batch list, not into this repo alone.
