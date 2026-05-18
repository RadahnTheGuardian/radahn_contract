fx_version 'cerulean'
game 'gta5'
lua54 'yes'
description 'Radahn JAIL System'
version '1.0.0'

ui_page 'web/ui.html'

files {
    'web/ui.html',
    'web/styles.css',
    'web/script.js'
}

shared_scripts {
    '@es_extended/imports.lua',
    '@ox_lib/init.lua',
    'config.lua'
}

client_scripts {
    'client/main.lua',
    'client/garage.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
}
