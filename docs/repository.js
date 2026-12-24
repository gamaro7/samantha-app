const REPOSITORY=(()=>{const owner=location.hostname.match(/^([a-z0-9-]+)\.github\.io$/i),name=location.pathname.split('/')[1];return owner&&name?`${owner[1]}/${name}`:null})();
