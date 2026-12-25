/* i3dNut SALA LAB — configuración aislada.
   Este archivo apunta exclusivamente al proyecto Supabase LAB.
   La publishable key es pública por diseño; nunca colocar aquí una secret/service_role key. */
window.I3D_CONFIG = Object.freeze({
  LAB_MODE: true,
  SUPABASE_URL: 'https://vajuymdinxiykycvmvmy.supabase.co',
  SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_yfpkhROJ0okw5XZsl519UQ_ntZrIbBj'
});
if (window.I3D_CONFIG.SUPABASE_URL !== 'https://vajuymdinxiykycvmvmy.supabase.co') {
  throw new Error('SALA LAB bloqueado: configuración fuera del proyecto aislado.');
}
