///|
extern "js" fn lazy_cleanup_fixture(mode : Int32) -> BrowserHost =
  #|(mode) => {
  #|  const key=Symbol.for('f4ah6o.bdf.pageLayout');
  #|  const host={style:{},children:[1],cleared:0,disposed:0,replaceChildren(){this.children=[];this.cleared++}};
  #|  const ready=mode===1?Promise.resolve(1):mode===2?Promise.reject(new Error('page failed')):new Promise(()=>{});
  #|  host[key]={lazy:{ready},dispose(){host.disposed++}};
  #|  return host;
  #|}

///|
extern "js" fn replace_lazy_record(host : BrowserHost) -> Unit =
  #|(host) => {host[Symbol.for('f4ah6o.bdf.pageLayout')]={dispose(){host.disposed+=100}}}

///|
extern "js" fn lazy_cleanup_counts(host : BrowserHost) -> String =
  #|(host) => `${host.cleared}:${host.disposed}:${host.children.length}`

///|
async test "lazy wait cleans up its host when cancelled" {
  let host = lazy_cleanup_fixture(0)
  let events : Array[String] = []
  @async.with_task_group(group => {
    let task = group.spawn(() => {
      if @async.handle_cancellation(() => await_lazy_pages(host)) is None {
        events.push("cancelled")
      }
    })
    @async.sleep(1)
    task.cancel()
  })
  assert_eq(events, ["cancelled"])
  assert_eq(lazy_cleanup_counts(host), "1:1:0")
}

///|
async test "cancelled lazy wait does not clear a newer page record" {
  let host = lazy_cleanup_fixture(0)
  @async.with_task_group(group => {
    let task = group.spawn(() => {
      ignore(@async.handle_cancellation(() => await_lazy_pages(host)))
    })
    @async.sleep(1)
    replace_lazy_record(host)
    task.cancel()
  })
  assert_eq(lazy_cleanup_counts(host), "0:0:1")
}

///|
async test "lazy wait cleans up errors and retains successful mounts" {
  let success = lazy_cleanup_fixture(1)
  await_lazy_pages(success)
  assert_eq(lazy_cleanup_counts(success), "0:0:1")
  let failure = lazy_cleanup_fixture(2)
  let failed = try {
    await_lazy_pages(failure)
    false
  } catch {
    _ => true
  }
  assert_true(failed)
  assert_eq(lazy_cleanup_counts(failure), "1:1:0")
}
