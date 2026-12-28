{
  // The appearance chosen in « Mon compte » (lib/data/app_state.dart), as shared_preferences keeps it.
  const chosen = localStorage.getItem('flutter.brightness');
  if (chosen) document.getElementById('dark').media = JSON.parse(chosen) === 'dark' ? 'all' : 'not all';
}
