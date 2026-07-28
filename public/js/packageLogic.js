const get = (id) => document.getElementById(id);

const msg = get('pkg-message');
const file = get('pkg-file');

msg.addEventListener('input', () => {
    if (msg.value.includes('[FILE]'))
        get('file-field').classList.toggle('hidden', false);
    else
        get('file-field').classList.toggle('hidden', true);
    
});

file.addEventListener('change', () => {
    if (file.files.length === 0) {
        return;
    }
    get('pkg-file-name').innerText = 'File: ' + file.files[0].name;
});