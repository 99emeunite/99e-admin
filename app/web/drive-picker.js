// Google's picker, where an administrator chooses the Drive folder of the receipts. Google's loader
// is fetched at the first opening only.
(() => {
  let loaded = null;
  const load = () =>
    (loaded ??= new Promise((resolve, reject) => {
      const script = document.createElement('script');
      script.src = 'https://apis.google.com/js/api.js';
      script.onload = () => gapi.load('picker', { callback: resolve, onerror: reject });
      script.onerror = reject;
      document.head.append(script);
    }).catch((error) => {
      loaded = null;
      throw error;
    }));

  // The id of the folder picked, null if the window is closed.
  window.pickDriveFolder = async (accessToken, apiKey, appId) => {
    await load();
    const { picker } = google;
    return new Promise((resolve) => {
      const folders = new picker.DocsView(picker.ViewId.FOLDERS)
        .setIncludeFolders(true)
        .setSelectFolderEnabled(true)
        .setMimeTypes('application/vnd.google-apps.folder');
      new picker.PickerBuilder()
        .addView(folders)
        .setOAuthToken(accessToken)
        .setDeveloperKey(apiKey)
        .setAppId(appId)
        .setLocale('fr')
        .setTitle('Choisissez le dossier des tickets')
        .setCallback((data) => {
          if (data.action === picker.Action.PICKED) resolve(data.docs[0].id);
          if (data.action === picker.Action.CANCEL) resolve(null);
        })
        .build()
        .setVisible(true);
    });
  };
})();
