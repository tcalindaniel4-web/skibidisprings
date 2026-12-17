const fs = require('node:fs')
const assert = require('node:assert/strict')
process.chdir(require('node:path').resolve(__dirname, '..'))
const project = JSON.parse(fs.readFileSync('default.project.json', 'utf8'))
assert.deepEqual(project.servePlaceIds, [0], 'Rojo implicit trebuie să fie local')
const {ReplicatedStorage: rs, ServerStorage: storage, ServerScriptService: server, StarterPlayer: starter} = project.tree
for (const node of [rs, storage, server, starter, starter.StarterPlayerScripts]) {
  assert.equal(node.$ignoreUnknownInstances, true, 'Protejează obiectele gestionate în Studio')
}
assert.equal(rs.Shared.$path, 'src/shared')
assert.equal(server.Server.$path, 'src/server')
assert.equal(starter.StarterPlayerScripts.Client.$path, 'src/client')
for (const name of ['MotelBlender', 'Supercar', 'PalmTree']) {
  assert.ok(fs.statSync(storage[name].$path).size > 0, name)
}
for (const file of ['client/Main.client', 'client/UI/Inventory', 'client/UI/Hotbar',
  'client/UI/InventoryState', 'client/UI/WorldMap', 'client/Cars.client', 'shared/Icons',
  'shared/Config', 'server/Main.server', 'server/Services/InventoryService',
  'server/Services/TravelService', 'server/Services/CarService', 'server/Services/MapBuilders']) {
  assert.ok(fs.statSync('src/' + file + '.luau').size > 0, file)
}
const data = fs.readFileSync('src/server/Services/DataService.luau', 'utf8')
assert.match(data, /local STORE_NAME = if IS_STUDIO then "PlayerData_Studio_v1" else "PlayerData_v1"/)
console.log('OK: Rojo local, obiecte Studio, module esențiale și separare DataStore')
