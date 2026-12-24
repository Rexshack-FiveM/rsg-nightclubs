// Lists the files in html/media and html/sounds. Lua asks once at start.
const fs = require('fs')
const path = require('path')
const read = (folder, ending) => {
  try {
    return fs.readdirSync(path.join(GetResourcePath(GetCurrentResourceName()), 'html', folder)).filter((name) => ending.test(name) && name.length <= 160).sort().slice(0, 2000)
  } catch {
    return []
  }
}
on('rsg-nightclubs:server:scan', () => {
  emit('rsg-nightclubs:server:files', read('media', /\.(mp3|m4a|ogg|wav|flac|mp4|webm)$/i), read('sounds', /\.(mp3|ogg|wav)$/i))
})
