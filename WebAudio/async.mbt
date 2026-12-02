///|
/// - **Overlay**: raii-async
///
/// Zero-dependency MoonBit `async` suspension and task launcher (`native + js`).

///|
async fn[T, E : Error] suspend_audio(
  f : ((T) -> Unit, (E) -> Unit) -> Unit,
) -> T raise E = "%async.suspend"

///|
/// Launch a non-failing MoonBit `async` task on both `native` and `js` targets.
pub fn run_async_task(f : async () -> Unit noraise) -> Unit = "%async.run"
