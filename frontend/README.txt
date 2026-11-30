GLANCE APP - HOW TO OPEN
========================

1. Extract this zip. You get a folder called  glance_app
2. Android Studio -> File -> Open -> select the glance_app folder
3. Open the Terminal tab (bottom of Android Studio) and run these ONCE:

       flutter create --org com.glance --project-name glance_app .
       flutter pub get

   (The first command only adds the android/ folder. It does NOT touch your
    lib/ folder or your pubspec.yaml.)

4. Pick an emulator/phone at the top and press the green Run button.
   You should see the text "GLANCE".

Folder map (Clean Architecture):
    lib/presentation  -> what the user sees (pages, widgets, bloc)
    lib/domain        -> rules (entities, use cases, repository interfaces)
    lib/data          -> server + phone storage (models, datasources, repo impl)
    lib/core          -> shared helpers (theme, network, utils, router)

Start with:
    lib/presentation/auth/pages/login_page.dart
    lib/presentation/auth/pages/signup_page.dart
