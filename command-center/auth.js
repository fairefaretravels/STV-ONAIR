// Sign-in gate for the Command Center.
// SECURITY NOTE: this script only controls what is shown in the browser.
// Real protection must come from the server: enable Row Level Security on every table
// and allow reads and writes only for the CEO account. Anyone can view the source of a
// static page, so never place real confidential data in these files.
(function () {
  const cfg = window.HQ_CONFIG || {};
  const gate = document.getElementById('gate');
  const msg = document.getElementById('gate-msg');
  const form = document.getElementById('gate-form');
  const signOutBtn = document.getElementById('signout');

  function unlock(user) {
    document.body.removeAttribute('data-locked');
    gate.hidden = true;
    window.HQ_USER = user;
    document.dispatchEvent(new CustomEvent('hq:unlocked', { detail: user }));
  }
  function lock(text) {
    document.body.setAttribute('data-locked', '');
    gate.hidden = false;
    if (text) msg.textContent = text;
  }

  if (!cfg.supabaseUrl || !cfg.supabaseAnonKey) {
    lock('Sign-in is not set up yet. This workspace stays locked until it is connected to the authentication service.');
    form.hidden = true;
    return;
  }

  // Connected path: sign in with Supabase Auth, then confirm the CEO role.
  import('https://esm.sh/@supabase/supabase-js@2').then(({ createClient }) => {
    const sb = createClient(cfg.supabaseUrl, cfg.supabaseAnonKey);
    async function checkSession() {
      const { data } = await sb.auth.getSession();
      if (!data.session) return lock('Sign in to continue.');
      // Role check for the interface only. The database must enforce the same rule.
      const { data: row } = await sb.from('employees').select('role').eq('user_id', data.session.user.id).eq('role', 'ceo').maybeSingle();
      if (!row) { await sb.auth.signOut(); return lock('This account does not have access to the Command Center.'); }
      unlock(data.session.user);
    }
    form.addEventListener('submit', async (e) => {
      e.preventDefault();
      msg.textContent = 'Signing in...';
      const { error } = await sb.auth.signInWithPassword({
        email: form.email.value.trim(),
        password: form.password.value
      });
      if (error) return lock('Sign-in failed. Check your email and password.');
      form.password.value = '';
      checkSession();
    });
    signOutBtn && signOutBtn.addEventListener('click', async () => { await sb.auth.signOut(); lock('Signed out.'); });
    lock('Sign in to continue.');
    checkSession();
  }).catch(() => lock('Could not load the sign-in service. The workspace stays locked.'));
})();
