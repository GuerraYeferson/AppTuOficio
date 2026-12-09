<?php

namespace Database\Seeders;

use App\Models\Trade;
use Illuminate\Database\Seeder;

class TradeSeeder extends Seeder
{
    public function run(): void
    {
        $trades = [
            'Albañil',
            'Electricista',
            'Gasfitero',
            'Pintor',
            'Carpintero',
            'Cerrajero',
            'Soldador',
            'Yesero',
            'Techador',
            'Jardinero',
            'Cocinero',
            'Paseador',
            'Limpieza',
        ];

        foreach ($trades as $name) {
            Trade::firstOrCreate(['name' => $name]);
        }
    }
}
