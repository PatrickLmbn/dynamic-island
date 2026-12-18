cmake_minimum_required(VERSION 3.20)

project(dynamic-island LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(ECM REQUIRED NO_MODULE)
list(APPEND CMAKE_MODULE_PATH ${ECM_MODULE_PATH})

find_package(Qt6 6.5 REQUIRED COMPONENTS Core Gui Qml Quick DBus)
find_package(KF6Config REQUIRED)
find_package(KF6GlobalAccel QUIET)
find_package(LayerShellQt REQUIRED)

if(CMAKE_INSTALL_PREFIX_INITIALIZED_TO_DEFAULT)
    set(CMAKE_INSTALL_PREFIX "$ENV{HOME}/.local" CACHE PATH "Install prefix" FORCE)
endif()

add_executable(dynamic-island
    src/main.cpp
    src/audiocontroller.cpp
    src/audiomonitor.cpp
    src/bluetoothcontroller.cpp
    src/brightnessmonitor.cpp
    src/calendarcontroller.cpp
    src/clipboardcontroller.cpp
    src/fullscreencontroller.cpp
    src/islandconfig.cpp
    src/islandscreen.cpp
    src/jobprogresscontroller.cpp
    src/kdeconnectcontroller.cpp
    src/mpriscontroller.cpp
    src/networkcontroller.cpp
    src/notificationcontroller.cpp
    src/powercontroller.cpp
    src/privacymonitor.cpp
    src/sessioncontroller.cpp
    src/shelfcontroller.cpp
    src/statusnotifiercontroller.cpp
    src/systemmonitor.cpp
    src/volumemonitor.cpp
    src/wallpapercolor.cpp
)

target_include_directories(dynamic-island PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/src)

target_link_libraries(dynamic-island PRIVATE
    Qt6::Core
    Qt6::Gui
    Qt6::Qml
    Qt6::Quick
    Qt6::DBus
    KF6::ConfigCore
    LayerShellQt::Interface
)

if(KF6GlobalAccel_FOUND)
    target_compile_definitions(dynamic-island PRIVATE HAVE_KF6_GLOBALACCEL=1)
    target_link_libraries(dynamic-island PRIVATE KF6::GlobalAccel)
endif()

qt_add_resources(dynamic-island "qml"
    PREFIX "/"
    FILES
        qml/Island.qml
        qml/WaterdropShape.qml
        qml/CollapsedPill.qml
        qml/ExpandedView.qml
        qml/IconButton.qml
        qml/Waveform.qml
        qml/Slider.qml
        qml/ToggleSwitch.qml
        qml/TrayBar.qml
        qml/TrayContextMenu.qml
        qml/TrayPanel.qml
        qml/TraySideBar.qml
        qml/NotificationBell.qml
        qml/CopyProgress.qml
        qml/CalendarPanel.qml
        qml/ClipboardPanel.qml
        qml/ShelfPanel.qml
        qml/NotificationPanel.qml
        qml/TextButton.qml
)

install(TARGETS dynamic-island DESTINATION bin)

# The launchers are generated so they point at wherever the binary was
# actually installed instead of a hard-coded home directory.
set(ISLAND_EXEC "${CMAKE_INSTALL_PREFIX}/bin/dynamic-island")
configure_file(packaging/dynamic-island.desktop.in
        "${CMAKE_CURRENT_BINARY_DIR}/dynamic-island.desktop" @ONLY)
configure_file(packaging/dynamic-island.desktop.autostart.in
        "${CMAKE_CURRENT_BINARY_DIR}/dynamic-island.autostart.desktop" @ONLY)

install(FILES "${CMAKE_CURRENT_BINARY_DIR}/dynamic-island.desktop"
        DESTINATION share/applications)
if(DEFINED ENV{XDG_CONFIG_HOME} AND NOT "$ENV{XDG_CONFIG_HOME}" STREQUAL "")
    set(ISLAND_AUTOSTART_DIR "$ENV{XDG_CONFIG_HOME}/autostart")
else()
    set(ISLAND_AUTOSTART_DIR "$ENV{HOME}/.config/autostart")
endif()

install(FILES "${CMAKE_CURRENT_BINARY_DIR}/dynamic-island.autostart.desktop"
        DESTINATION "${ISLAND_AUTOSTART_DIR}"
        RENAME dynamic-island.desktop)
