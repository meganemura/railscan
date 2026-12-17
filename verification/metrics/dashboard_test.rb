# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "dashboard"

# The page and the badges from invented lines of kpi.jsonl: a number, a
# number the run does not have, and a failed run.
class DashboardTest < Minitest::Test
  def test_experiments_are_visible_without_becoming_main
    settings = %w[self_results isolated_results rescue_exits forward_results index_write_value combined_parameters].to_h { [_1, false] }
    make = lambda do |hour, count, switches, status = 0, total = 10|
      data = { "target_commit" => "b" * 40, "return_settings" => switches,
               "types" => { "methods_typed" => count, "methods" => total, "calls" => 13, "untyped_calls" => 3,
                            "ivars_typed" => 1, "ivars" => 4, "types_from_bodies" => false },
               "parameters" => { "on" => { "typed" => 2, "total" => 6, "missing" => 0 } },
               "everything_on" => { "methods" => 10, "fixed_names" => 2, "free_renamable" => 7, "check_false" => 3 },
               "rename" => { "share_of_free" => 0.99 }, "hand_written" => { "signature_lines" => 0 } }
      row = line("2026-12-15T0#{hour}00Z-aaaaaaa", "shop" => { "status" => status, "kpi" => data })
      JSON.generate(JSON.parse(row).merge("ref" => "try/<box>")) + "\n"
    end
    branches = make.call(1, 3, settings) + make.call(2, 5, settings, 1) + make.call(3, 6, settings, 0, 9) +
               make.call(4, 7, settings.merge("index_write_value" => true)) + make.call(5, 8, nil) + make.call(6, 4, settings)
    Dir.mktmpdir do |dir|
      Dashboard.build(history, dir, branches)
      html = File.read("#{dir}/index.html")
      assert_includes html, "branch try/&lt;box&gt;"
      assert_includes html, "4/10 · 6 left (+1)"
      refute_includes html, "5/10 ·"
      assert_includes html, "10/13 · 3 left"
      assert_includes html, "on 2/6 · 4 left"
      assert_includes html, "7/8 · 1 left</td><td>0</td><td>—</td><td>3</td><td>—</td>"
      assert_equal Dashboard.badges(Dashboard.runs(history)), Dir["#{dir}/badge*.json"].to_h { [File.basename(_1), JSON.parse(File.read(_1))] }
    end
  end

  def test_parameter_rows_do_not_carry_a_count_to_another_run
    data = { "off" => { "typed" => 0, "total" => 4, "missing" => 1 },
             "partial" => { "typed" => 1, "total" => 2, "missing" => 0 },
             "losses" => ["Box#< → untyped"],
             "passes" => { "self_results" => "ran", "forward_results" => "disabled" } }
    target = { "status" => 0, "kpi" => { "parameters" => data } }
    rows = line("2026-12-15T0100Z-bbbbbbb", "box" => target) +
           line("2026-12-16T0100Z-ccccccc", "box" => target.merge("status" => 1))
    html = Dashboard.parameters(Dashboard.runs(rows))
    assert_equal 1, html.scan("Box#\&lt; → untyped").size
    assert_includes html, "<td>0/4 (1 missing)</td><td>—</td><td>1/2</td>"
    assert_includes html, "forward_results: disabled, self_results: ran"
    assert_includes html, "<td>box</td><td>—</td><td>—</td><td>—</td>"
    assert_equal "—", Dashboard.parameter_count(data["off"].merge("missing" => 4))
    refute_includes html, "0%"
  end

  def test_a_request_for_a_type_counts_as_graded
    counts = { "places" => 4, "real" => 1, "false" => 0, "unsure" => 1, "asks" => 1, "ungraded" => 1 }
    assert_equal [0.75, nil], Dashboard.graded.call("check" => counts)
  end

  def line(run, targets) = "#{JSON.generate("run" => run, "sigfactory" => "a" * 40, "targets" => targets)}\n"

  def kpi(share, false_lines: nil)
    { "version" => 1, "rename" => { "share_of_free" => share },
      "check" => { "false" => false_lines, "reasons" => false_lines ? {} : { "false" => "no ledger of graded check lines exists yet" } },
      "trust" => { "lean_theorems" => 12, "lean_sorry" => 0, "lean_axioms" => 0 } }
  end

  def history
    line("2026-12-14T0100Z-aaaaaaa", "parcels" => { "status" => 0, "kpi" => kpi(0.4) }, "crates" => { "status" => 0, "kpi" => kpi(0.5) }) +
      line("2026-12-15T0100Z-bbbbbbb", "parcels" => { "status" => 0, "kpi" => kpi(0.45) }, "crates" => { "status" => 0, "kpi" => kpi(0.5) }) +
      line("2026-12-15T0900Z-ccccccc", "parcels" => { "status" => 0, "kpi" => kpi(0.5) }, "crates" => { "status" => 1, "kpi" => nil })
  end

  def test_return_deltas_use_the_last_matching_settings
    off = %w[self_results isolated_results rescue_exits forward_results index_write_value].to_h { [_1, false] }
    on = off.transform_values { true }
    single = off.merge("isolated_results" => true)
    chart = Dashboard.chart("types-methods", "Methods", "戻り", value: Dashboard.at("types", "methods_typed"))
    table = lambda do |points|
      rows = points.each_with_index.map do |(count, settings), i|
        data = { "types" => { "methods_typed" => count }, "return_settings" => settings }
        line("2026-12-1#{i}T0100Z-aaaaaaa", "shop" => { "status" => 0, "kpi" => data })
      end
      runs = Dashboard.runs(rows.join)
      Dashboard.latest(runs, chart, "shop" => Dashboard.series(runs, chart, "shop"))
    end
    assert_equal 2, table.call([[105, off], [108, on], [107, nil], [105, off]]).scan("±0").size
    assert_equal 2, table.call([[105, single], [108, on], [105, off], [106, single]]).scan("+1").size
    index = off.merge("index_write_value" => true)
    legacy = off.except("index_write_value")
    assert_equal 2, table.call([[105, off], [106, index], [105, off]]).scan("±0").size
    assert_equal 2, table.call([[105, index], [102, off], [106, index]]).scan("+1").size
    assert_equal 2, table.call([[105, legacy], [105, legacy]]).scan("–").size
    [nil, {}, off.merge("self_results" => nil), on, legacy, index].each do |unknown|
      assert_equal 2, table.call([[105, off], [108, unknown]]).scan("–").size
    end
  end

  def test_the_latest_value_with_its_changes_and_the_goal_line
    page = Dashboard.page(Dashboard.runs(history))

    assert_includes page, %(runs/2026-12-15T0900Z-ccccccc/parcels.json">50%</a>)
    assert_includes page, "+5 pt</td>"
    assert_includes page, "+10 pt</td>"
    assert_includes page, "goal 90%"
  end

  def test_everything_on_is_a_goal_beside_the_usual_share
    on = kpi(0.4).merge("everything_on" => { "share_of_free" => 0.55 })
    page = Dashboard.page(Dashboard.runs(line("2026-12-16T0100Z-ddddddd", "parcels" => { "status" => 0, "kpi" => on })))
    chart = page[page.index("Goal 2 with everything on")..][0, 1500]

    assert_includes chart, ">55%</a>"
    assert_includes Dashboard.page(Dashboard.runs(history)), "the run wrote no everything_on.share_of_free"
  end

  def test_a_failed_run_is_a_mark_and_a_missing_number_says_why
    page = Dashboard.page(Dashboard.runs(history))

    assert_includes page, "failed: the run failed (exit 1)"
    assert_includes page, "crates, 2026-12-15T0900Z-ccccccc: the run failed (exit 1)"
    assert_includes page, "not measured: no ledger of graded check lines exists yet"
    refute_match(/false check lines.*>0</m, page[page.index("Goal 1: false check lines")..][0, 400])
  end

  def test_the_badges_take_the_first_target_that_has_the_number
    Dir.mktmpdir do |dir|
      Dashboard.build(history, dir)
      rename = JSON.parse(File.read("#{dir}/badge-rename.json"))
      false_lines = JSON.parse(File.read("#{dir}/badge-false-lines.json"))

      assert_equal "50%", rename["message"]
      assert_equal "orange", rename["color"]
      assert_equal "not measured", false_lines["message"]
      assert_equal "12", JSON.parse(File.read("#{dir}/badge-theorems.json"))["message"]
      assert File.file?("#{dir}/index.html")
    end
  end

  def test_no_run_yet_is_a_page_that_says_so
    assert_includes Dashboard.page([]), "No run has written KPIs yet."
  end

  def test_text_from_a_line_is_escaped
    page = Dashboard.page(Dashboard.runs(line("2026-12-15T0100Z-aaaaaaa", "p" => { "status" => 0, "kpi" => {
      "check" => { "false" => nil, "reasons" => { "false" => "<b>" } } } })))

    assert_includes page, "&lt;b&gt;"
    refute_includes page, "<b>"
  end
end
