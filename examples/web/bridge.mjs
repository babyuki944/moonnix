export async function loadMoonNix(bytes) {
  const { instance } = await WebAssembly.instantiate(bytes, {spectest:{print_char:()=>{}}})
  const api = instance.exports
  return (source, mode = 0) => {
    api.reset()
    for (const scalar of source) api.push_scalar(scalar.codePointAt(0))
    const length = api.run_nix(mode)
    const result = []
    for (let i=0; i<length; i++) result.push(String.fromCodePoint(api.read_scalar(i)))
    return result.join('')
  }
}
