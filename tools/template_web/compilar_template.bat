@echo off
rem Compila o template de exportacao Web (sem threads) do Godot 4.7.2 so com o que o Cinza e Aco usa.
rem Uso: compilar_template.bat [tamanho^|velocidade]   (otimizacao -Os ou -O2; padrao: tamanho)
rem Saida: godot_src\bin\godot.web.template_release.wasm32.nothreads.zip
call C:\Users\Matheus\godot_build\emsdk\emsdk_env.bat >nul 2>&1
set PATH=C:\Users\Matheus\godot_build\venv\Scripts;%PATH%
cd /d C:\Users\Matheus\godot_build\godot_src

set OTIM=size
if /i "%1"=="velocidade" set OTIM=speed

rem Desligado porque o jogo nao usa (conferido nos scripts e cenas):
rem  - navegacao 2D/3D, XR, fisica 2D, GUI avancada (Tree, TextEdit, RichTextLabel...)
rem  - Jolt: o projeto usa o GodotPhysics3D (padrao do motor quando nada e escolhido)
rem  - servidor de texto avancado (HarfBuzz/ICU). ATENCAO: o servidor fb vem DESLIGADO por padrao e tem de ser ligado
rem    (module_text_server_fb_enabled=yes), senao o jogo fica sem NENHUM texto (foi o erro da primeira versao)
rem  - rede (enet, websocket, webrtc, upnp, mbedtls), mp3, theora, camera, csg, gridmap, regex, jsonrpc,
rem    importadores de modelo em tempo de execucao (gltf/fbx), vhacd, visual_shader, mobile_vr, openxr, webxr
python -m SCons platform=web target=template_release threads=no optimize=%OTIM% lto=thin -j6 ^
  disable_navigation_2d=yes disable_navigation_3d=yes disable_xr=yes disable_physics_2d=yes disable_advanced_gui=yes ^
  module_text_server_adv_enabled=no module_text_server_fb_enabled=yes module_jolt_physics_enabled=no ^
  module_openxr_enabled=no module_webxr_enabled=no module_mobile_vr_enabled=no ^
  module_mbedtls_enabled=no module_enet_enabled=no module_upnp_enabled=no module_webrtc_enabled=no module_websocket_enabled=no ^
  module_mp3_enabled=no module_theora_enabled=no module_camera_enabled=no module_csg_enabled=no module_gridmap_enabled=no ^
  module_regex_enabled=no module_jsonrpc_enabled=no module_vhacd_enabled=no module_visual_shader_enabled=no ^
  module_fbx_enabled=no module_gltf_enabled=no
