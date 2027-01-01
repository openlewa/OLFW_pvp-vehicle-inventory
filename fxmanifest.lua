fx_version 'cerulean'
game 'gta5'

name 'pvp-vehicle-inventory'
author 'openlewa'
description 'Shared personal vehicle inventory + salvage after destruction'
version '1.0.0'

lua54 'yes'
use_experimental_fxv2_oal 'yes'

shared_script 'config.lua'

client_script 'client.lua'

server_script 'server.lua'

dependencies {
    'ox_inventory',
    'nd-pvp-bridge',
    'ND_Core'
}
