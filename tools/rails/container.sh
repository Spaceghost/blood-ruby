#!/usr/bin/env bash
set -euo pipefail
[[ "$PWD" == /redmine && "$RAILS_ENV" == test && "$BUNDLE_FROZEN" == true ]]
ruby_on_core() { taskset -c "$BR_CPU" bundle exec ruby "$@"; }
version=${BR_COMPONENT_VERSION:?}
adapter=("-I/out/adapter/gems/blood-ruby-inflector-$version/lib:/out/adapter/gems/blood-ruby-activesupport-$version/lib")
artifacts=(/artifacts/blood-ruby-{inflector,activesupport}-"$version".gem)
install_adapter() {
  BLOOD_RUBY_INFLECTOR_LIB=/artifacts gem install --local --force --ignore-dependencies \
    --install-dir /out/adapter --no-document "${artifacts[@]}"
  sha256sum "${artifacts[@]}" >"/out/$1.sha256"
}
native_env=(
  BLOOD_RUBY_PRISM_LIB=/blood-ruby/libblood_ruby_prism.so
  BLOOD_RUBY_BCRYPT_LIB=/blood-ruby/libblood_ruby_bcrypt.so
  BLOOD_RUBY_COMMONMARKER_LIB=/blood-ruby/libblood_ruby_commonmarker.so
  BLOOD_RUBY_NOKOGIRI_LIB=/blood-ruby/libblood_ruby_nokogiri.so
)
files=(test/unit/{issue,project}_test.rb test/unit/lib/redmine/pagination_test.rb
       test/functional/{account,projects,issues}_controller_test.rb)
run_tests='ARGV.shift(Integer(ARGV.shift)).each { |file| require File.expand_path(file) }'
case "$1" in
  install)
    bundle install --jobs 2 --retry 2
    ;;
  setup)
    bundle exec rake db:migrate >/out/migrate.log
    bundle exec ruby -Itest test/unit/issue_test.rb --seed 42 >/out/fixtures.log
    tail -3 /out/fixtures.log
    ;;
  test)
    install_adapter tests
    ruby_on_core "${adapter[@]}" /work/test-yaml-emitter.rb | tee /out/yaml-emitter.log
    ruby_on_core "${adapter[@]}" /work/test-deep-keys.rb | tee /out/deep-keys.log
    ruby_on_core "${adapter[@]}" /work/test-deep-dup.rb | tee /out/deep-dup.log
    ruby_on_core "${adapter[@]}" /work/test-query.rb | tee /out/query.log
    ruby_on_core "${adapter[@]}" /work/test-transliteration.rb | tee /out/transliteration.log
    ruby_on_core "${adapter[@]}" /work/test-action-view.rb | tee /out/action-view.log
    ruby_on_core "${adapter[@]}" /work/test-interpolation.rb | tee /out/interpolation.log
    ruby_on_core "${adapter[@]}" /work/test-inflector.rb /redmine | tee /out/parity.log
    for mode in stock adapter; do
      extra=()
      if [[ $mode == adapter ]]; then extra=("${adapter[@]}" -r/work/rails/activate.rb); fi
      ruby_on_core -Itest "${extra[@]}" -e "$run_tests" \
        "${#files[@]}" "${files[@]}" --seed 42 --verbose >"/out/$mode.log" 2>&1 ||
        { tail -35 "/out/$mode.log"; exit 1; }
      tail -3 "/out/$mode.log"
    done
    ;;
  vm-test)
    export GEM_HOME=/opt/gems/ruby/3.4.0 GEM_PATH=/opt/gems/ruby/3.4.0
    export BUNDLE_WITHOUT=development:test:minimagick
    tar -xzf /opt/redmine.tar.gz --strip-components=1 --no-same-owner
    cp /opt/database.yml config/database.yml
    cp /work/rails/Redmine.lock Gemfile.lock
    cp /opt/test.sqlite3 db/blood_ruby.sqlite3
    # Both interpreters load the same mocking library, without starting
    # the optional developer tools bundled in Redmine's test group.
    mocha="$GEM_HOME/gems/mocha-4.0.0/lib"
    [[ -f $mocha/mocha.rb ]]
    cmd=(ruby)
    if [[ $BR_TEST_ENGINE == blood-ruby ]]; then
      cmd=(env "${native_env[@]}" /blood-ruby/blood-ruby)
    fi
    prefix="/out/vm-tests-$BR_TEST_ENGINE"
    sha256sum /opt/redmine.tar.gz db/blood_ruby.sqlite3 Gemfile.lock \
      /work/rails/container.sh /blood-ruby/blood-ruby /blood-ruby/libblood_ruby_{prism,bcrypt,commonmarker,nokogiri}.so \
      "${files[@]}" >"$prefix.sha256"
    "${cmd[@]}" -v >"$prefix.version"
    echo "Testing six original Redmine files with $BR_TEST_ENGINE"
    taskset -c "$BR_CPU" "${cmd[@]}" -I"$mocha" -Itest -e "$run_tests" \
      "${#files[@]}" "${files[@]}" --seed 42 --verbose >"$prefix.log" 2>&1 ||
      { tail -35 "$prefix.log"; exit 1; }
    tail -3 "$prefix.log"
    ;;
  extensions)
    export GEM_HOME=/opt/gems/ruby/3.4.0 GEM_PATH=/opt/gems/ruby/3.4.0
    export "${native_env[@]}"
    br=/blood-ruby/blood-ruby
    for test in markdown parser password documents fragments reparent scrub; do
      file=/work/rails/$test.rb
      taskset -c "$BR_CPU" ruby "$file" >"/out/$test.cruby"
      taskset -c "$BR_CPU" "$br" "$file" >"/out/$test.blood-ruby"
      diff -u "/out/$test.cruby" "/out/$test.blood-ruby"
      echo "Matched $test on $(wc -l <"/out/$test.cruby") lines."
    done
    # Check the two implementations against each other, keeping the
    # generated values in the pipes and out of logs and reports.
    create='print BCrypt::Password.create("test fixture", cost: 4)'
    verify='abort unless BCrypt::Password.new(STDIN.read).is_password?("test fixture")'
    ruby -rbcrypt -e "$create" | "$br" -rbcrypt -e "$verify"
    "$br" -rbcrypt -e "$create" | ruby -rbcrypt -e "$verify"
    echo "Both runtimes verified the other runtime’s bcrypt test value."
    taskset -c "$BR_CPU" ruby /work/rails/messages.rb write | taskset -c "$BR_CPU" "$br" /work/rails/messages.rb read
    taskset -c "$BR_CPU" "$br" /work/rails/messages.rb write | taskset -c "$BR_CPU" ruby /work/rails/messages.rb read
    echo "Both runtimes read each other’s signed Active Support messages."
    ;;
  pages)
    export GEM_HOME=/opt/gems/ruby/3.4.0 GEM_PATH=/opt/gems/ruby/3.4.0
    export BUNDLE_WITHOUT=development:test:minimagick ROUNDS=6
    # Running all six orders gives each interpreter two turns in each
    # position. Without a previous build, alternate four pairs as before.
    order=("cruby blood-ruby" "blood-ruby cruby" "cruby blood-ruby" "blood-ruby cruby")
    inputs=(/opt/redmine.tar.gz /opt/test.sqlite3 /work/rails/Redmine.lock /work/rails/{pages.rb,container.sh}
            /blood-ruby/blood-ruby /blood-ruby/libblood_ruby_{prism,bcrypt,commonmarker,nokogiri}.so)
    if [[ -n ${BR_PREVIOUS:-} ]]; then
      order=("cruby previous blood-ruby" "blood-ruby previous cruby"
             "previous blood-ruby cruby" "cruby blood-ruby previous"
             "blood-ruby cruby previous" "previous cruby blood-ruby")
      inputs+=("$BR_PREVIOUS")
    fi
    # A partial run must never validate against an older set of samples.
    : > /out/pages-build.sha256
    sha256sum "${inputs[@]}" >/out/pages-start.sha256
    for slot in "${!order[@]}"; do
      export ORDER_SLOT=$slot
      read -ra engines <<< "${order[slot]}"
      for engine in "${engines[@]}"; do
        cmd=(ruby)
        if [[ $engine == blood-ruby ]]; then
          cmd=(env "${native_env[@]}" /blood-ruby/blood-ruby)
        elif [[ $engine == previous ]]; then
          cmd=(env "${native_env[@]}" "$BR_PREVIOUS")
        fi
        echo "Rendering six Redmine pages with $engine, group $((slot + 1))/${#order[@]}"
        prefix="/out/pages-$engine-$slot"
        sample=$(mktemp "$prefix.XXXXXXXX")
        # Never let one process inherit another's database, caches or files.
        work=$(mktemp -d /redmine/app.XXXXXXXX)
        (
          cd "$work" &&
          tar -xzf /opt/redmine.tar.gz --strip-components=1 --no-same-owner &&
          cp /opt/database.yml config/database.yml &&
          cp /work/rails/Redmine.lock Gemfile.lock &&
          cp /opt/test.sqlite3 db/blood_ruby.sqlite3 &&
          taskset -c "$BR_CPU" "${cmd[@]}" /work/rails/pages.rb "$sample"
        ) >"$prefix.log" 2>&1 || { tail -30 "$prefix.log" >&2; exit 1; }
        rm -rf -- "$work"
        [[ -s $sample ]]
        mv "$sample" "$prefix.json"
      done
    done
    sha256sum --check --quiet /out/pages-start.sha256
    mv /out/pages-start.sha256 /out/pages-build.sha256
    ;;
  database)
    export VM_GEMS=/opt/gems/ruby/3.4.0
    taskset -c "$BR_CPU" ruby --disable-gems /work/rails/probe.rb --database
    echo "$BR_CPU" >/out/database.cpu
    ;;
  probe|quick)
    flags=()
    if [[ $1 == quick ]]; then flags=(--quick); fi
    export BR=${BR:-/blood-ruby/blood-ruby}
    export VM_GEMS
    VM_GEMS=$(mktemp -d /out/vm-gems-XXXXXXXX)
    trap 'rm -rf "$VM_GEMS"' EXIT
    "$BR" gem install --local --ignore-dependencies --install-dir "$VM_GEMS" "${artifacts[@]}"
    sha256sum "${artifacts[@]}" >"/out/$1.sha256"
    taskset -c "$BR_CPU" ruby --disable-gems /work/rails/probe.rb "${flags[@]}"
    echo "$BR_CPU" >"/out/$1.cpu"
    ;;
  measure)
    install_adapter measure
    export ROUNDS=7
    trace=$(mktemp /out/calls-XXXXXXXX)
    trap 'rm -f "$trace"' EXIT
    ruby_on_core /work/rails/requests.rb trace "$trace"
    ruby_on_core "${adapter[@]}" /work/rails/requests.rb attributes /out/attributes.json
    for mode in stock adapter; do
      ruby_on_core "${adapter[@]}" /work/rails/replay.rb "$mode" "$trace" "/out/replay-$mode.json"
    done
    for i in 0 1 2 3; do
      export ORDER_SEED=$((27182+i))
      # A balanced Latin square. Each mode occupies each slot once and
      # follows every other mode once. All four see the same route order.
      case "$i" in
        0) modes=(stock text adapter yaml) ;;
        1) modes=(text yaml stock adapter) ;;
        2) modes=(yaml adapter text stock) ;;
        3) modes=(adapter stock yaml text) ;;
      esac
      for slot in "${!modes[@]}"; do
        export ORDER_SLOT=$slot
        mode=${modes[$slot]}
        ruby_on_core "${adapter[@]}" /work/rails/requests.rb "$mode" "/out/requests-$mode-$i.json"
      done
    done
    echo "$BR_CPU" >/out/measure.cpu
    ;;
  *) exit 2 ;;
esac
