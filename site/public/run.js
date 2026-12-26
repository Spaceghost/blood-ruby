// Run each submission in a disposable web worker. Only three WASI calls
// exist here. No filesystem, environment variables, or network callbacks.
self.onmessage = ({data: {module, source, dump}}) => {
  const input = new TextEncoder().encode((dump ? '#!blood-ruby --dump\n' : '') + source)
  const result = new Uint8Array(128 * 1024)
  let read = 0, used = 0, status = 0, truncated = false
  const exit = new Error('program exit')
  const host = {
    fd_read(fd, vectors, count, bytes) {
      if (fd !== 0) return 8
      const view = new DataView(vm.exports.memory.buffer)
      const start = read
      for (let i = 0; i < count && read < input.length; i++) {
        const offset = view.getUint32(vectors+i*8,true)
        const size = view.getUint32(vectors+i*8+4,true)
        const slice = input.subarray(read, read+size)
        new Uint8Array(view.buffer,offset,slice.length).set(slice)
        read += slice.length
      }
      view.setUint32(bytes,read-start,true)
      return 0
    },
    fd_write(fd, vectors, count, bytes) {
      if (fd !== 1 && fd !== 2) return 8
      const view = new DataView(vm.exports.memory.buffer)
      let written = 0
      for (let i = 0; i < count; i++) {
        const offset = view.getUint32(vectors+i*8,true)
        const size = view.getUint32(vectors+i*8+4,true)
        const keep = Math.min(size,result.length-used)
        if (keep < size) truncated = true
        if (keep) result.set(new Uint8Array(view.buffer,offset,keep),used)
        written += size
        used += keep
      }
      view.setUint32(bytes,written,true)
      return 0
    },
    proc_exit(code) { status = code; throw exit }
  }
  const vm = new WebAssembly.Instance(module, {wasi_snapshot_preview1: host})
  postMessage({started:true})
  try {
    vm.exports._start()
  } catch (error) {
    if (error !== exit) {
      postMessage({status:1, text:'The VM stopped. Try a smaller program or reduce recursion.'})
      return
    }
  }
  const text = new TextDecoder().decode(result.subarray(0,used))
  postMessage({status,text:text+(truncated ? '\n[Output truncated at 128 KiB]' : '')})
}
