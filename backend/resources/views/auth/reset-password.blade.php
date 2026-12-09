<!DOCTYPE html>
<html lang="es">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>Recuperar contraseña | TuOficio</title>
    <style>
        * { box-sizing: border-box; }
        body {
            margin: 0;
            min-height: 100vh;
            display: grid;
            place-items: center;
            padding: 24px;
            background: #f4f6f8;
            color: #17212b;
            font-family: Arial, sans-serif;
        }
        main {
            width: min(100%, 440px);
            padding: 32px;
            border-radius: 16px;
            background: white;
            box-shadow: 0 12px 36px #17212b14;
        }
        h1 { margin: 0 0 8px; font-size: 24px; }
        p { color: #596773; line-height: 1.5; }
        label { display: block; margin: 18px 0 6px; font-weight: 600; }
        input {
            width: 100%;
            padding: 12px;
            border: 1px solid #c8d0d8;
            border-radius: 8px;
            font: inherit;
        }
        button {
            width: 100%;
            margin-top: 24px;
            padding: 13px;
            border: 0;
            border-radius: 8px;
            background: #176b58;
            color: white;
            font: inherit;
            font-weight: 700;
            cursor: pointer;
        }
        .error {
            margin-top: 16px;
            padding: 12px;
            border-radius: 8px;
            background: #fff0ef;
            color: #a3261d;
        }
    </style>
</head>
<body>
<main>
    <h1>Nueva contraseña</h1>
    <p>Elige una contraseña nueva para volver a ingresar a TuOficio.</p>

    @if (session('reset_error'))
        <div class="error" role="alert">{{ session('reset_error') }}</div>
    @endif

    @if ($errors->any())
        <div class="error" role="alert">{{ $errors->first() }}</div>
    @endif

    <form method="POST" action="{{ route('password.update') }}">
        @csrf
        <input type="hidden" name="token" value="{{ $token }}">

        <label for="email">Correo electrónico</label>
        <input
            id="email"
            type="email"
            name="email"
            value="{{ old('email', $email) }}"
            autocomplete="email"
            required
        >

        <label for="password">Nueva contraseña</label>
        <input
            id="password"
            type="password"
            name="password"
            minlength="8"
            autocomplete="new-password"
            required
        >

        <label for="password_confirmation">Confirma la contraseña</label>
        <input
            id="password_confirmation"
            type="password"
            name="password_confirmation"
            minlength="8"
            autocomplete="new-password"
            required
        >

        <button type="submit">Guardar contraseña</button>
    </form>
</main>
</body>
</html>
