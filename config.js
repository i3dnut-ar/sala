/* i3dNut SALA LAB — configuración aislada.
   No conectar este archivo a Supabase de producción.
   La clave se completa únicamente con la anon/publishable key generada por
   la instancia local de Supabase. No usar service_role ni secret keys. */
window.I3D_CONFIG = Object.freeze({
  SUPABASE_URL: 'http://127.0.0.1:54321',
  SUPABASE_ANON_KEY: ''
});
if (!/^https?:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/.test(window.I3D_CONFIG.SUPABASE_URL)) {
  throw new Error('SALA LAB bloqueado: solo se permite Supabase local.');
}
