    <header class="nav">
      <div class="container nav-inner">
        <a class="brand" href="/">
          <img class="brand-icon" src="/assets/icon.webp" alt="" width="40" height="40" />
          <span class="brand-name">ShotMats</span>
        </a>
        <nav class="nav-links" aria-label="{{common.navigation}}">
          <button type="button" class="menu" aria-controls="destinations" aria-expanded="false" aria-label="{{common.menu}}"><span></span></button>
          <div class="destinations" id="destinations">
            <a href="/#features">{{common.features}}</a>
            <a href="/#foldables">{{common.foldables}}</a>
            <a href="/shortcuts">{{common.shortcuts}}</a>
            <a href="/support">{{common.support}}</a>
            <a href="/press">{{common.press}}</a>
          </div>
          <button type="button" class="nav-cta" data-open-download>{{common.invite}}</button>
        </nav>
      </div>
    </header>
    <dialog class="modal" id="download-dialog" aria-labelledby="invite-title">
      <button type="button" class="dismiss" aria-label="{{common.close}}">×</button>
      <img class="modal-icon" src="/assets/icon.webp" alt="" width="64" height="64" />
      <h2 id="invite-title" tabindex="-1" data-success="{{common.received}}">{{common.requestAccess}}</h2>
      <form method="post" action="/api/invites">
        <p>{{common.review}}</p>
        <label for="email">{{common.email}}</label>
        <input id="email" name="email" type="email" autocomplete="email" maxlength="254" required autofocus />
        <fieldset>
          <legend>{{common.device}}</legend>
          <div class="devices">
            <label><input type="radio" name="device" value="iPhone" required />iPhone</label>
            <label><input type="radio" name="device" value="iPad" />iPad</label>
            <label><input type="radio" name="device" value="Mac" />Mac</label>
          </div>
        </fieldset>
        <small>{{common.systems}}</small>
        <p role="alert" hidden data-invalid="{{common.invalid}}" data-busy="{{common.busy}}" data-failure="{{common.failure}}"></p>
        <button class="btn-primary" data-sending="{{common.sending}}">{{common.invite}}</button>
        <small><a href="/privacy#invites">{{common.privacy}}</a> · <a href="mailto:hello@shotmats.com?subject=ShotMats%20TestFlight">hello@shotmats.com</a></small>
      </form>
      <div class="receipt" hidden>
        <p>{{common.next}}</p>
        <button class="btn-primary">{{common.close}}</button>
      </div>
    </dialog>
    <script defer src="/site.js"></script>
